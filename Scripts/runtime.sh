#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/dist/Sela.app/Contents"
licenses="$app/Resources/Licenses"
mkdir -p "$licenses/DevKit/docs"
kit="$PWD/.build/siwc"
cp "$kit/LICENSE" "$kit/THIRD_PARTY_NOTICES.md" "$licenses/DevKit/"
cp "$kit/docs/dependency-inventory.json" "$licenses/DevKit/docs/"
cp Bridge/node_modules/esbuild/LICENSE.md "$licenses/esbuild.txt"
cp .build/sela-chatgpt.cjs "$app/Resources/"
cd .build
runtime=node-v24.24.0-darwin-arm64
curl -fsSL --retry 3 "https://nodejs.org/dist/v24.24.0/$runtime.tar.gz" -o "$runtime.tar.gz"
echo "a729e07b7a04780eaf657544ab0a6d6c25a64a06f835cbc4caf50d9fe4126e14  $runtime.tar.gz" | shasum -a 256 -c -
tar -xzf "$runtime.tar.gz" "$runtime/bin/node" "$runtime/LICENSE"
cp "$runtime/LICENSE" "$licenses/node.txt"
install -m 755 "$runtime/bin/node" "$app/MacOS/sela-node"
codesign --force --sign "${SELA_SIGN_IDENTITY:--}" --identifier io.github.andri1-7.sela.node "$app/MacOS/sela-node"
