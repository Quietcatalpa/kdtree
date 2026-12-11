#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.."
example_dir=examples/quickstart
IFS=$' \t\r' read -r -a request < "$example_dir/request.txt"

actual=$(mktemp "${TMPDIR:-/tmp}/kdtree-quickstart.XXXXXX")
trap 'rm -f -- "$actual"' EXIT
moon run cmd/main -- "${request[@]}" > "$actual"
diff -u -- "$example_dir/expected_output.txt" "$actual"
printf '%s\n' 'OK: output matches expected_output.txt'
