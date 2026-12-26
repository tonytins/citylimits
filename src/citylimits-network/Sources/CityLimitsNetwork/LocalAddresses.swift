import NIOCore

/// The addresses this computer has on the networks it's on.
public enum LocalAddresses {
    /// The most likely to be what others reach it by first: one on a home network, then any other
    /// over IPv4, then IPv6. Empty when it's on no network.
    public static func all() -> [String] {
        let devices = (try? System.enumerateDevices()) ?? []
        let addresses = devices.compactMap { $0.address?.ipAddress }
        let ranked = addresses.compactMap { address in rank(address).map { (rank: $0, address: address) } }
        // The order the system gives them in holds within a kind.
        return ranked.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element.address)
    }

    // Nil for an address nobody else can use: this computer's own, or one that needs a device named.
    static func rank(_ address: String) -> Int? {
        if address.contains(":") {
            let text = address.lowercased()
            return text == "::1" || text.hasPrefix("fe80:") || text.contains("%") ? nil : 2
        }
        let parts = address.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4, parts[0] != 127, parts[0] != 169 || parts[1] != 254 else { return nil }
        let isHome = parts[0] == 192 && parts[1] == 168 || parts[0] == 10 || parts[0] == 172 && (16...31).contains(parts[1])
        return isHome ? 0 : 1
    }
}
