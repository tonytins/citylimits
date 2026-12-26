"""Checks the recorded conversations beside it with none of CityLimits' own code, so the protocol
is what docs/network.md says and not only what the game does. It needs Python's `cryptography`
47 or later:  uv run --with cryptography python check.py"""

import base64, hashlib, hmac, pathlib, sys
from cryptography.hazmat.primitives.asymmetric.mlkem import MLKEM768PrivateKey
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305

sha256 = lambda data: hashlib.sha256(data).digest()
raw = lambda private: private.public_key().public_bytes_raw()
nonce = lambda number: bytes(4) + number.to_bytes(8, "little")


def hkdf(secret, salt, info, count):
    key, block, out = hmac.digest(salt or bytes(32), secret, "sha256"), b"", b""
    while len(out) < count:
        block = hmac.digest(key, block + info + bytes([len(out) // 32 + 1]), "sha256")
        out += block
    return out[:count]


class Classical:
    public_bytes, locked_bytes = 32, 32

    def __init__(self, seed):
        self.key = X25519PrivateKey.from_private_bytes(seed)
        self.public = raw(self.key)

    def open(self, locked):
        shared = self.key.exchange(X25519PublicKey.from_public_bytes(locked))
        return hkdf(shared, b"", b"citylimits/1 x25519" + locked + self.public, 32)


class Hybrid:
    """X-Wing, from draft-connolly-cfrg-xwing-kem."""

    public_bytes, locked_bytes = 1216, 1120

    def __init__(self, seed):
        expanded = hashlib.shake_256(seed).digest(96)
        self.lattice, self.curve = MLKEM768PrivateKey.from_seed_bytes(expanded[:64]), X25519PrivateKey.from_private_bytes(expanded[64:])
        self.public = raw(self.lattice) + raw(self.curve)

    def open(self, locked):
        first, second = self.lattice.decapsulate(locked[:1088]), self.curve.exchange(X25519PublicKey.from_public_bytes(locked[1088:]))
        return hashlib.sha3_256(first + second + locked[1088:] + raw(self.curve) + rb"\.//^" + b"\\").digest()


class Noise:
    def __init__(self, name, prologue):
        self.hash = self.chain = sha256(name)
        self.key = None
        self.mix(prologue)

    def mix(self, data):
        self.hash = sha256(self.hash + data)

    def secret(self, secret):
        out = hkdf(secret, self.chain, b"", 64)
        self.chain, self.key, self.number = out[:32], out[32:], 0

    def open(self, sealed):
        opened = ChaCha20Poly1305(self.key).decrypt(nonce(self.number), sealed, self.hash)
        self.number += 1
        self.mix(sealed)
        return opened


def check(path):
    kind = Hybrid if path.stem == "hybrid" else Classical
    name = "XWing" if kind is Hybrid else "25519"
    values, lines, said = {}, [], []
    for line in path.read_text().splitlines():
        mark, rest = line[0], line[2:]
        if mark == "!":
            word, *data = rest.split()
            values.setdefault(word, []).extend(map(bytes.fromhex, data))
        elif mark == "=":
            said.append(rest)
        elif mark in "<>":
            lines.append((mark, rest.split(" ")))
    public = lambda who: Classical(values[who][0]).public + (Hybrid(values[who][1]).public if kind is Hybrid else b"")
    own = lambda who: kind(values[who][-1])
    once = kind(values["once"][0])

    assert lines[0][1][:3] == ["hello", "citylimits/1", path.stem]
    assert all(words[0] == "shake" for _, words in lines[1:4]) and all(words[0] == "sealed" for _, words in lines[4:])
    data = [base64.b64decode(words[-1], validate=True) for _, words in lines]
    noise = Noise(f"Noise_pqXX_{name}_ChaChaPoly_SHA256".encode(), f"citylimits/1 {path.stem}".encode())

    assert data[0] == once.public
    noise.mix(data[0]); noise.mix(b"")
    locked = data[1][: kind.locked_bytes]
    noise.mix(locked); noise.secret(once.open(locked))
    assert noise.open(data[1][kind.locked_bytes : -16]) == public("host") and noise.open(data[1][-16:]) == b""
    size = kind.locked_bytes + 16
    noise.secret(own("host").open(noise.open(data[2][:size])))
    assert noise.open(data[2][size:-16]) == public("player") and noise.open(data[2][-16:]) == b""
    noise.secret(own("player").open(noise.open(data[3][:-16])))
    assert noise.open(data[3][-16:]) == b""

    keys, sent = hkdf(b"", noise.chain, b"", 64), {">": 0, "<": 0}
    for (mark, _), sealed, text in zip(lines[4:], data[4:], said, strict=True):
        key = keys[:32] if mark == ">" else keys[32:]
        assert ChaCha20Poly1305(key).decrypt(nonce(sent[mark]), sealed, b"").decode() == text
        sent[mark] += 1
    print(f"{path.name}: as docs/network.md says, {len(lines)} lines")


for path in sorted(pathlib.Path(__file__).parent.glob("*.txt")):
    check(path)
