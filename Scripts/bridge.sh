#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
kit="$PWD/.build/siwc"
revision=0a36fefeb913055c8c7a1a29b63d82b96b2e841a
if [[ ! -d "$kit/.git" ]]; then
    git clone --no-checkout https://github.com/openai/sign-in-with-chatgpt-devkit.git "$kit"
fi
git -C "$kit" checkout --detach "$revision"
git -C "$kit" diff --exit-code "$revision"
(
    cd "$kit"
    npm ci -w @siwc/local --include-workspace-root --ignore-scripts --no-audit --no-fund
    npm run build -w @siwc/local
)
npm ci --prefix Bridge --ignore-scripts --no-audit --no-fund
Bridge/node_modules/.bin/esbuild Bridge/main.mjs --platform=node --target=node24 --bundle --format=cjs \
    --alias:@siwc/local="$kit/packages/local/dist/index.js" --outfile=.build/sela-chatgpt.cjs
node --test Bridge/client.test.mjs Bridge/test/oauth.mjs
