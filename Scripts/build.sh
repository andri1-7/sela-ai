#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -s)" != Darwin ]]; then
    echo "Sela.app memerlukan macOS dan Xcode. Gunakan swift test untuk tes inti di Linux." >&2
    exit 1
fi
swift build -c release --product Sela
bin="$(swift build -c release --show-bin-path)"
app="$PWD/dist/Sela.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/Sela" "$app/Contents/MacOS/Sela"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/Sela.icns "$app/Contents/Resources/"
for bundle in "$bin"/*.bundle; do
    if [[ -d "$bundle" ]]; then ditto "$bundle" "$app/Contents/Resources/$(basename "$bundle")"; fi
done
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign "${SELA_SIGN_IDENTITY:--}" --identifier io.github.andri1-7.sela "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" "$PWD/dist/Sela-macOS.zip"
echo "Sela siap di $app"
