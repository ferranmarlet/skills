#!/usr/bin/env bash
set -euo pipefail

input="${1:?usage: render.sh <diagram.mmd> [output.svg]}"
output="${2:-$(mktemp -d)/$(basename "${input%.mmd}").svg}"
tmp_dir="$(mktemp -d)"
trap 'rm -rf "${tmp_dir}"' EXIT
puppeteer_config="${tmp_dir}/puppeteer.json"
# Render to a temp file, so an old output can never pass for a successful render.
tmp_output="${tmp_dir}/$(basename "${output}")"

echo '{"args":["--no-sandbox"]}' > "${puppeteer_config}"
status=0
npx -y @mermaid-js/mermaid-cli@11.4.2 -p "${puppeteer_config}" -i "${input}" -o "${tmp_output}" 2>&1 \
  | { grep -v '^npm notice' || true; } || status=$?

if [[ "${status}" -ne 0 || ! -s "${tmp_output}" ]]; then
  echo "render failed: ${input}" >&2
  exit 1
fi
mv "${tmp_output}" "${output}"
echo "rendered:   ${output}"
