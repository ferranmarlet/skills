#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

terraform_dir="$(cd "${1:?usage: tf-graph.sh <terraform-dir> [work-dir]}" && pwd -P)"
work_dir="${2:-$(mktemp -d)}"
mkdir -p "${work_dir}"
work_dir="$(cd "${work_dir}" && pwd -P)"
copy_dir="${work_dir}/tf"

# Local modules can live outside the terraform dir (source = "../modules/x"), so
# follow those references to find every directory the copy needs.
module_dirs=("${terraform_dir}")
for ((i = 0; i < ${#module_dirs[@]}; i++)); do
  dir="${module_dirs[i]}"
  tf_files=("${dir}"/*.tf)
  ((${#tf_files[@]})) || continue
  while IFS= read -r source_path; do
    [[ -d "${dir}/${source_path}" ]] || continue
    resolved="$(cd "${dir}/${source_path}" && pwd -P)"
    [[ " ${module_dirs[*]} " == *" ${resolved} "* ]] || module_dirs+=("${resolved}")
  done < <(grep -hoE '(^|[[:space:]{])source[[:space:]]*=[[:space:]]*"\.\.?/[^"]*"' "${tf_files[@]}" \
    | sed -E 's/^[^"]*"([^"]*)"$/\1/')
done

# Copy relative to the closest common parent, so "../" paths still resolve.
copy_root="${terraform_dir}"
for dir in "${module_dirs[@]}"; do
  until [[ "${dir}/" == "${copy_root%/}/"* ]]; do
    copy_root="$(dirname "${copy_root}")"
  done
done

rm -rf "${copy_dir}"
for dir in "${module_dirs[@]}"; do
  target="${copy_dir}/$(realpath --relative-to="${copy_root}" "${dir}")"
  mkdir -p "${target}"
  rsync -a --exclude .terraform --exclude '*.tfstate*' "${dir}/" "${target}/"
done
run_dir="${copy_dir}/$(realpath --relative-to="${copy_root}" "${terraform_dir}")"
printf 'terraform {\n  backend "local" {}\n}\n' > "${run_dir}/backend_override.tf"

(cd "${run_dir}" && terraform init -input=false -no-color > "${work_dir}/init.log" 2>&1) || {
  echo "terraform init failed, see ${work_dir}/init.log" >&2
  exit 1
}
(cd "${run_dir}" && terraform graph -no-color > "${work_dir}/graph.dot")

{ grep -- '->' "${work_dir}/graph.dot" || true; } \
  | sed -E 's/^[[:space:]]*"([^"]+)" -> "([^"]+)";?$/\1 -> \2/' \
  | sort -u > "${work_dir}/edges.txt"

# Prints "<module key>|<dir>" for the root and every module init resolved, remote ones included.
list_modules() {
  local manifest=".terraform/modules/modules.json"
  if [[ -f "${manifest}" ]]; then
    tr -d '\n' < "${manifest}" | grep -oE '\{[^{}]*\}' \
      | sed -nE 's/.*"Key": *"([^"]*)".*"Dir": *"([^"]*)".*/\1|\2/p'
  else
    echo '|.'
  fi
}

(
  cd "${run_dir}"
  while IFS='|' read -r key dir; do
    prefix=""
    [[ -z "${key}" ]] || prefix="module.${key//./.module.}."
    tf_files=("${dir}"/*.tf)
    ((${#tf_files[@]})) || continue
    { grep -HnE '^(resource|data) "' "${tf_files[@]}" || true; } \
      | sed -E "s#^\./##; s/^([^:]+):([0-9]+):(resource|data) \"([^\"]+)\" \"([^\"]+)\".*/\1:\2 \3 ${prefix}\4.\5/"
  done < <(list_modules)
) | sort > "${work_dir}/inventory.txt"

awk '{print $3}' "${work_dir}/inventory.txt" | sed -E 's/^(module\.[^.]+\.)+//; s/\.[^.]+$//' \
  | sort | uniq -c | sort -rn > "${work_dir}/types.txt"

echo "work dir:   ${work_dir}"
echo "edges:      $(wc -l < "${work_dir}/edges.txt") -> ${work_dir}/edges.txt"
echo "inventory:  $(wc -l < "${work_dir}/inventory.txt") blocks -> ${work_dir}/inventory.txt"
echo "types:      $(wc -l < "${work_dir}/types.txt") resource types -> ${work_dir}/types.txt"
echo "raw graph:  ${work_dir}/graph.dot"
