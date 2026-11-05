#!/usr/bin/env bash
set -euo pipefail

infra_dir="$(cd "${1:?usage: tf-graph.sh <terraform-dir> [work-dir]}" && pwd)"
work_dir="${2:-$(mktemp -d)}"
copy_dir="${work_dir}/tf"

rm -rf "${copy_dir}"
mkdir -p "${copy_dir}"
rsync -a --exclude .terraform --exclude '*.tfstate*' "${infra_dir}/" "${copy_dir}/"
printf 'terraform {\n  backend "local" {}\n}\n' > "${copy_dir}/backend_override.tf"

(cd "${copy_dir}" && terraform init -input=false -no-color > "${work_dir}/init.log" 2>&1) || {
  echo "terraform init failed, see ${work_dir}/init.log" >&2
  exit 1
}
(cd "${copy_dir}" && terraform graph -no-color > "${work_dir}/graph.dot")

grep -- '->' "${work_dir}/graph.dot" \
  | sed -E 's/^[[:space:]]*"([^"]+)" -> "([^"]+)";?$/\1 -> \2/' \
  | sort -u > "${work_dir}/edges.txt"

(cd "${infra_dir}" && grep -nE '^(resource|data) "' ./*.tf) \
  | sed -E 's#^\./##; s/^([^:]+):([0-9]+):(resource|data) "([^"]+)" "([^"]+)".*/\1:\2 \3 \4.\5/' \
  | sort > "${work_dir}/inventory.txt"

awk '{print $3}' "${work_dir}/inventory.txt" | sed -E 's/\.[^.]+$//' \
  | sort | uniq -c | sort -rn > "${work_dir}/types.txt"

echo "work dir:   ${work_dir}"
echo "edges:      $(wc -l < "${work_dir}/edges.txt") -> ${work_dir}/edges.txt"
echo "inventory:  $(wc -l < "${work_dir}/inventory.txt") blocks -> ${work_dir}/inventory.txt"
echo "types:      $(wc -l < "${work_dir}/types.txt") resource types -> ${work_dir}/types.txt"
echo "raw graph:  ${work_dir}/graph.dot"
