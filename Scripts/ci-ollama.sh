#!/bin/bash
# Run only on a disposable Apple Silicon runner. Nothing here ships in Sela.app.
set -euo pipefail
: "${RUNNER_TEMP:?This smoke test requires a clean GitHub Actions runner}"
dir="$(mktemp -d "$RUNNER_TEMP/sela-ollama.XXXXXX")"
curl -fsSL --retry 3 https://github.com/ollama/ollama/releases/download/v0.40.22/ollama-darwin.tgz -o "$dir/ollama.tgz"
echo "52d17a0e4611b998c30aab437361a93503e0a9d0c9dc89e8f7eec21794aaa042  $dir/ollama.tgz" | shasum -a 256 -c -
tar -xzf "$dir/ollama.tgz" -C "$dir"
bin="$(find "$dir" -type f -name ollama -print | head -n 1)"
test -x "$bin"
export OLLAMA_NO_CLOUD=1 OLLAMA_HOST=127.0.0.1:11434 OLLAMA_MODELS="$dir/models"
"$bin" serve > "$dir/server.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
curl --fail --silent --show-error --retry 6 --retry-connrefused "http://$OLLAMA_HOST/api/status" | jq -e '.cloud.disabled == true'
kill -0 "$pid"
curl --fail-with-body --silent --show-error --retry 2 -H 'Content-Type: application/json' \
  -d '{"model":"qwen3:1.7b","stream":false}' "http://$OLLAMA_HOST/api/pull" | jq -e '.status == "success"'
curl -fsS "http://$OLLAMA_HOST/api/tags" | jq '.models[] | {name, model, size, digest}'
SELA_TEST_LOCAL_OLLAMA=1 swift test --skip-build --filter StrictFreeTests.testRealLocalOllama
