#!/usr/bin/env bash
# Gathers the licences of the packages the game is built with into its resources, where About
# CityLimits shows them. Run it after a dependency is added or updated, then look at what changed. The
# ones it doesn't gather, Micropolis.txt, Figtree.txt, and Overpass.txt, are kept by hand.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHECKOUTS="$ROOT/src/citylimits-client/.build/checkouts"
LICENCES="$ROOT/src/citylimits-client/Sources/CityLimits/Resources/Licences"

swift package --package-path "$ROOT/src/citylimits-client" resolve

cat "$ROOT/LICENSE" >"$LICENCES/CityLimits.txt"
for package in raylib-swift Hudini GitVersion swift-cst; do
    cat "$CHECKOUTS/$package/LICENSE" >"$LICENCES/$package.txt"
done
{
    cat "$CHECKOUTS/Nightwing/LICENSE"
    printf '\n\nLua, which Nightwing runs\n\n'
    # Lua has its licence at the end of its main header.
    sed -n '/^\* Copyright (C)/,/^\*\*\*/{/^\*\*\*/d;s/^\* \{0,1\}//;p;}' "$CHECKOUTS/Nightwing/Sources/CLua/lua/lua.h"
} >"$LICENCES/Nightwing.txt"
raylib="$CHECKOUTS/raylib-swift/Sources/CRaylib/raylib"
{
    cat "$raylib/LICENSE"
    printf '\n\nGLFW, which raylib opens its window with\n\n'
    cat "$raylib/external/glfw/LICENSE.md"
} >"$LICENCES/raylib.txt"

# Apple's share one licence, to which some add an exception that only lets people do more, and
# each may have a notice that goes with it.
{
    cat "$CHECKOUTS/swift-log/LICENSE.txt"
    for package in "$CHECKOUTS"/swift-*; do
        name="$(basename "$package")"
        [[ "$name" == swift-cst ]] && continue
        grep -q 'Version 2.0, January 2004' "$package/LICENSE.txt" || { echo "$name isn't under the Apache License 2.0." >&2; exit 1; }
        if [[ -f "$package/NOTICE.txt" ]]; then printf '\n\n%s\n\n' "$name" && cat "$package/NOTICE.txt"; fi
    done
} >"$LICENCES/Apple.txt"
