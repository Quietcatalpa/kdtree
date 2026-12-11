#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.."
example_dir=examples/quickstart
IFS=$' \t\r' read -r -a request < "$example_dir/request.txt"

normalize_crlf() {
  local line
  while IFS= read -r line; do
    printf '%s\n' "${line%$'\r'}"
  done
  printf '%s' "$line"
}

actual=$(mktemp "${TMPDIR:-/tmp}/kdtree-quickstart.XXXXXX")
trap 'rm -f -- "$actual"' EXIT
moon run cmd/main -- "${request[@]}" > "$actual"
diff -u -L expected_output.txt -L actual \
  <(normalize_crlf < "$example_dir/expected_output.txt") <(normalize_crlf < "$actual")
printf '%s\n' 'OK: output matches expected_output.txt'
