#!/usr/bin/env bash
set -euo pipefail

input="${1:?usage: render.sh <diagram.mmd> [output.svg]}"
output="${2:-$(mktemp -d)/$(basename "${input%.mmd}").svg}"
puppeteer_config="$(mktemp --suffix=.json)"
trap 'rm -f "${puppeteer_config}"' EXIT

echo '{"args":["--no-sandbox"]}' > "${puppeteer_config}"
npx -y @mermaid-js/mermaid-cli@11.4.2 -p "${puppeteer_config}" -i "${input}" -o "${output}" 2>&1 | grep -v '^npm notice' || true

test -s "${output}" || { echo "render failed: ${input}" >&2; exit 1; }
echo "rendered:   ${output}"
