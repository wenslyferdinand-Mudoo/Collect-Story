#!/usr/bin/env bash
set -euo pipefail
scripts="$(cd "$(dirname "$0")" && pwd)"
sandbox="$(mktemp -d)"
trap 'rm -rf -- "$sandbox"' EXIT
mkdir -p "$sandbox/bin"
cat > "$sandbox/bin/adb" <<'ADB'
#!/usr/bin/env bash
set -u
if [ "${1:-}" = -s ]; then shift 2; fi
case "$*" in
  get-serialno) echo emulator-5554 ;;
  'shell getprop ro.kernel.qemu') if [ "$SCENARIO" = physical ]; then echo 0; else echo 1; fi ;;
  uninstall*|install*|'shell pm clear '*)
    echo "$*" >> "$CALL_LOG"
    if [[ "$*" == install* && "$SCENARIO" == install ]]; then exit 1; fi
    if [[ "$*" == 'shell pm clear '* && "$SCENARIO" == clear ]]; then echo Failed; else echo Success; fi ;;
  'logcat -c') if [ "$SCENARIO" = clearlogs ]; then exit 1; fi ;;
  'logcat -d -v threadtime')
    if [ "$SCENARIO" = logs ]; then exit 1; fi
    if [ "$SCENARIO" = emptylogs ]; then exit 0; fi
    if [ "$SCENARIO" = fatal ]; then echo 'FATAL EXCEPTION: main'; else echo healthy; fi ;;
  'shell pidof '*) if [ "$SCENARIO" != dead ]; then echo 12345; fi ;;
  *) : ;;
esac
ADB
printf '#!/usr/bin/env bash\nexit 0\n' > "$sandbox/bin/sleep"
chmod +x "$sandbox/bin/"*
export PATH="$sandbox/bin:$PATH"
export SMOKE_API_LABEL=api29
total=0
test_scenario() {
  local name="$1" expected="$2"
  export SCENARIO="$name" CALL_LOG="$sandbox/$name/calls.txt"
  mkdir -p "$sandbox/$name"
  (
    cd "$sandbox/$name"
    mkdir -p artifacts/{r8,no-minify,impeller-off,impeller-on}
    printf fixture > artifacts/r8/app-release.apk
    printf fixture > artifacts/no-minify/app-smoke.apk
    printf fixture > artifacts/impeller-off/collect-story-android-x86_64-impeller-off-smoke.apk
    printf fixture > artifacts/impeller-on/collect-story-android-x86_64-impeller-on-smoke.apk
    if [ "$name" = missing ]; then rm artifacts/r8/app-release.apk; fi
    actual=0
    bash "$scripts/android-smoke.sh" > run.log 2>&1 || actual=$?
    if [ "$actual" != "$expected" ]; then cat run.log; exit 1; fi
    if [ "$name" = physical ]; then test ! -e "$CALL_LOG"; fi
    if [ "$name" = healthy ]; then
      bash "$scripts/android-smoke-verify.sh" smoke-logs api29
      cp smoke-logs/api29/r8-status.txt "$sandbox/pass.txt"
      printf 'result=FAIL_OR_UNSTABLE\n' >> smoke-logs/api29/r8-status.txt
      if bash "$scripts/android-smoke-verify.sh" smoke-logs api29; then exit 1; fi
      rm smoke-logs/api29/r8-status.txt
      if bash "$scripts/android-smoke-verify.sh" smoke-logs api29; then exit 1; fi
      cp "$sandbox/pass.txt" smoke-logs/api29/r8-status.txt
      # API 34 evidence must also exist independently.
      if bash "$scripts/android-smoke-verify.sh" smoke-logs; then exit 1; fi
      cp -r smoke-logs/api29 smoke-logs/api34
      bash "$scripts/android-smoke-verify.sh" smoke-logs
    fi
  )
  total=$((total+1))
  echo "PASS: $name"
}
for scenario in healthy fatal dead install missing logs emptylogs clearlogs clear physical; do
  expected=1
  if [ "$scenario" = healthy ]; then expected=0; fi
  test_scenario "$scenario" "$expected"
done
echo "$total/10 smoke harness scenarios passed; independent gates also checked."
