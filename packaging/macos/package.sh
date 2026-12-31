#!/usr/bin/env bash
# Builds CityLimits for macOS, for Apple silicon and Intel in one app:
#
#   $DIST/citylimits-<version>-macos-universal.zip  holding CityLimits.app
#
# Usage: packaging/macos/package.sh
#
# Runs on a Mac, since Swift can't build a Mac app from another system, with Xcode 27 or later: 26
# can't find the build plugins when it builds for both kinds of Mac at once. The app is signed ad hoc, not with a Developer ID, so macOS warns about a downloaded copy;
# the readme says how to open one.

# shellcheck source=../env.sh
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"
parse_options "$@"
HERE="$ROOT/packaging/macos"

[[ "$(uname -s)" == Darwin ]] || fail "this script runs on a Mac; Swift can't build a Mac app from $(uname -s)."

build_app --arch arm64 --arch x86_64
BASENAME="citylimits-$VERSION-macos-universal"
echo "==> $APP $VERSION for macOS (arm64 and x86_64)"

# The game goes in Contents/MacOS, and everything else in Contents/Resources: the game looks for
# the folders of resources there, and codesign refuses an app with anything beside Contents.
SUFFIX=bundle
STAGE="$WORK/macos/$BASENAME"
stage "$STAGE"
BUNDLE="$WORK/macos/$APP.app"
GAME="$BUNDLE/Contents/MacOS/$EXE"
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Frameworks" "$BUNDLE/Contents/Resources"
mv "$STAGE/$EXE" "$GAME"
mv "$STAGE"/* "$BUNDLE/Contents/Resources/"
rmdir "$STAGE"
cp "$ROOT/icon.icns" "$BUNDLE/Contents/Resources/$APP.icns"
check_resources "$BUNDLE/Contents/Resources"

# ---- Libraries ----------------------------------------------------------------------------------
# Swift's libraries that newer systems have and the oldest one the game supports may not, such as
# libswiftCompatibilitySpan.dylib, are found through the run path, where the toolchain's folders on
# this machine come last. They go in Contents/Frameworks, which takes those folders' place. A system
# that has a library uses its own.
run_paths() { otool -l "$GAME" | awk '$1 == "cmd" { found = $2 == "LC_RPATH" } found && $1 == "path" { sub(/^ *path /, ""); sub(/ \(offset [0-9]+\)$/, ""); print }' | sort -u; }
linked() { otool -L "$1" | awk '/^\t/ { print $1 }' | sort -u; }

LOCAL_PATHS="$(run_paths | grep '^/' | grep -v '^/usr/lib/' || true)"
while IFS= read -r library; do
    [[ "$library" == @rpath/* ]] || continue
    found=
    while IFS= read -r folder; do
        if [[ -n "$folder" && -f "$folder/${library#@rpath/}" ]]; then found="$folder/${library#@rpath/}"; break; fi
    done <<<"$LOCAL_PATHS"
    [[ -n "$found" ]] || fail "couldn't find ${library#@rpath/}, which the game needs, to pack it."
    cp "$found" "$BUNDLE/Contents/Frameworks/"
    echo "packed ${library#@rpath/}"
done < <(linked "$GAME")
while IFS= read -r folder; do
    # From both kinds of Mac's halves of the game, which have the same ones.
    if [[ -n "$folder" ]]; then install_name_tool -delete_rpath "$folder" "$GAME" 2>/dev/null || fail "couldn't take $folder out of the game's run path."; fi
done <<<"$LOCAL_PATHS"
install_name_tool -add_rpath @executable_path/../Frameworks "$GAME" 2>/dev/null || fail "couldn't add the app's libraries to the game's run path."

# Nothing may come from this machine: a player's Mac has none of it.
LEFT="$(run_paths | grep '^/' | grep -v '^/usr/lib/' || true)"
[[ -z "$LEFT" ]] || fail "the game still looks for libraries in:"$'\n'"$LEFT"
for file in "$GAME" "$BUNDLE"/Contents/Frameworks/*; do
    [[ -f "$file" ]] || continue
    [[ "$(lipo -archs "$file")" == *x86_64* && "$(lipo -archs "$file")" == *arm64* ]] || fail "$(basename "$file") isn't for both kinds of Mac."
    LEFT="$(linked "$file" | grep -vE '^(/usr/lib/|/System/Library/|@rpath/)' || true)"
    [[ -z "$LEFT" ]] || fail "$(basename "$file") links a library that players won't have:"$'\n'"$LEFT"
done

# ---- Info.plist ---------------------------------------------------------------------------------
# The oldest system the game was built for, so an older one says so rather than failing to open it.
MINIMUM="$(otool -l "$GAME" | awk '$1 == "minos" { print $2 }' | sort -Vu | tail -n 1)"
[[ "$MINIMUM" =~ ^[0-9]+\.[0-9.]+$ ]] || fail "couldn't read the oldest macOS the game runs on; got '$MINIMUM'."
sed -e "s/@VERSION@/$VERSION/g" -e "s/@BUILD_SHA@/$BUILD_SHA/g" -e "s/@MINIMUM@/$MINIMUM/g" "$HERE/Info.plist.in" >"$BUNDLE/Contents/Info.plist"
plutil -lint "$BUNDLE/Contents/Info.plist" >/dev/null || fail "Info.plist isn't valid."

# ---- Signature ----------------------------------------------------------------------------------
# Files that were downloaded, such as art, bring a quarantine mark along.
xattr -cr "$BUNDLE"
# From the inside out, as the app's signature covers its libraries'.
for file in "$BUNDLE"/Contents/Frameworks/*; do
    if [[ -f "$file" ]]; then codesign --force --sign - "$file" || fail "couldn't sign $(basename "$file")."; fi
done
codesign --force --sign - "$BUNDLE" || fail "couldn't sign the app."
codesign --verify --strict --deep "$BUNDLE" || fail "the app's signature isn't valid."

# ---- .zip ---------------------------------------------------------------------------------------
OUT="$DIST/$BASENAME.zip"
rm -f "$OUT"
ditto -c -k --keepParent "$BUNDLE" "$OUT"

# The app as a player gets it, out of the zip, and kept from reading the rest of the repository,
# where the game was built.
UNZIPPED="$WORK/macos/unzipped"
rm -rf "$UNZIPPED"
ditto -x -k "$OUT" "$UNZIPPED"
codesign --verify --strict --deep "$UNZIPPED/$APP.app" || fail "the app's signature isn't valid once it's unzipped."
smoke_test sandbox-exec -p "(version 1)(allow default)(deny file-read* (subpath \"$ROOT\"))(allow file-read* (subpath \"$UNZIPPED\"))" "$UNZIPPED/$APP.app/Contents/MacOS/$EXE"
rm -rf "$UNZIPPED"
echo "wrote $OUT"
echo "==> done"
echo "This app needs macOS $MINIMUM or newer."
