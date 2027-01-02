#!/usr/bin/env bash
set -u -o pipefail
root="${1:-smoke-logs}"
shift || true
apis=("$@")
if [ "${#apis[@]}" -eq 0 ]; then apis=(api29 api34); fi
status=0
for api in "${apis[@]}"; do
  for variant in r8 no-minify impeller-off impeller-on; do
    file="$root/$api/$variant-status.txt"
    if [ ! -f "$file" ] || [ "$(grep -c '^result=' "$file")" != 1 ] || ! grep -Fxq 'result=PASS_STABLE_BASIC_PROCESS_CHECK' "$file"; then
      printf '::error::Missing or non-passing smoke evidence: %s/%s\n' "$api" "$variant"
      status=1
    fi
  done
done
exit "$status"
