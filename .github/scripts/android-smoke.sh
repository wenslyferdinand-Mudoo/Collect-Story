#!/usr/bin/env bash
set -u -o pipefail

PACKAGE="com.wensly.collectstory"
API_LABEL="${SMOKE_API_LABEL:-unknown-api}"
LOG_DIR="smoke-logs/${API_LABEL}"
# This diagnostic clears and uninstalls the app. Never target a physical device.
serial="$(adb get-serialno 2>/dev/null)" || exit 1
if [[ "$serial" != emulator-* ]] || [[ "$(adb -s "$serial" shell getprop ro.kernel.qemu | tr -d '\r')" != 1 ]]; then
  echo "Refusing to run destructive smoke diagnostics outside an Android emulator." >&2
  exit 1
fi
# Pin the verified emulator for every subsequent command.
adb() { command adb -s "$serial" "$@"; }
mkdir -p "$LOG_DIR" || exit 1
OVERALL_STATUS=0

capture_logs() {
  local label="$1"
  local full="$LOG_DIR/${label}-logcat-full.txt"
  local filtered="$LOG_DIR/${label}-logcat-filtered.txt"
  adb logcat -d -v threadtime > "$full" 2>&1 || return 1
  [ -s "$full" ] || return 1
  grep -E -i -C 40 'FATAL EXCEPTION|AndroidRuntime|Fatal signal|SIGSEGV|libflutter|Impeller|Vulkan|flutter_secure_storage|Keystore' "$full" > "$filtered" || true
}

run_smoke() {
  local label="$1"
  local apk="$2"
  local status="$LOG_DIR/${label}-status.txt"
  local launches="$LOG_DIR/${label}-launches.txt"
  local install_status=0
  local pid=""
  local attempt=1
  local alive_count=0
  local fatal_found="NO"
  local exception_line=""
  local start_line=1
  local end_line=1
  local clear_launch_status=0
  local clear_status=0
  local clear_output=""
  local evidence_status=0
  local result=""

  : > "$status"
  : > "$launches"
  echo "API=$API_LABEL APK=$apk" | tee -a "$status"
  if [ ! -s "$apk" ]; then
    echo "result=APK_MISSING" | tee -a "$status"
    OVERALL_STATUS=1
    return
  fi

  adb uninstall "$PACKAGE" >> "$status" 2>&1 || true
  adb install -r "$apk" 2>&1 | tee -a "$status"
  install_status=${PIPESTATUS[0]}
  echo "install_status=$install_status" | tee -a "$status"
  if [ "$install_status" -ne 0 ]; then
    echo "result=INSTALL_FAIL" | tee -a "$status"
    OVERALL_STATUS=1
    return
  fi

  adb logcat -c || evidence_status=1
  while [ "$attempt" -le 3 ]; do
    echo "===== launch_attempt=$attempt =====" | tee -a "$launches"
    adb shell am force-stop "$PACKAGE" >/dev/null 2>&1 || evidence_status=1
    adb shell monkey -p "$PACKAGE" -c android.intent.category.LAUNCHER 1 2>&1 | tee -a "$launches"
    local launch_status=${PIPESTATUS[0]}
    echo "launch_status=$launch_status" | tee -a "$launches"
    sleep 15
    pid="$(adb shell pidof "$PACKAGE" 2>/dev/null | tr -d '\r' || true)"
    echo "attempt=$attempt pid=${pid:-<empty>}" | tee -a "$status"
    if [ -n "$pid" ] && [ "$launch_status" -eq 0 ]; then
      alive_count=$((alive_count + 1))
    fi
    adb logcat -d -v threadtime > "$LOG_DIR/${label}-launch-$attempt-logcat.txt" 2>&1 || evidence_status=1
    [ -s "$LOG_DIR/${label}-launch-$attempt-logcat.txt" ] || evidence_status=1
    adb shell am force-stop "$PACKAGE" >/dev/null 2>&1 || evidence_status=1
    attempt=$((attempt + 1))
  done

  echo "===== pm clear then relaunch =====" | tee -a "$launches"
  clear_output="$(adb shell pm clear "$PACKAGE" 2>&1)" || clear_status=1
  printf '%s\n' "$clear_output" | tee -a "$launches"
  if ! printf '%s\n' "$clear_output" | tr -d '\r' | grep -Fxq 'Success'; then
    clear_status=1
  fi
  adb shell monkey -p "$PACKAGE" -c android.intent.category.LAUNCHER 1 2>&1 | tee -a "$launches"
  clear_launch_status=${PIPESTATUS[0]}
  sleep 15
  pid="$(adb shell pidof "$PACKAGE" 2>/dev/null | tr -d '\r' || true)"
  echo "pm_clear_relaunch_status=$clear_launch_status pid_after_pm_clear=${pid:-<empty>}" | tee -a "$status"
  adb logcat -d -v threadtime > "$LOG_DIR/${label}-pm-clear-logcat.txt" 2>&1 || evidence_status=1
  [ -s "$LOG_DIR/${label}-pm-clear-logcat.txt" ] || evidence_status=1
  capture_logs "$label" || evidence_status=1

  exception_line="$(grep -n -m 1 -E 'FATAL EXCEPTION|Fatal signal|SIGSEGV' "$LOG_DIR/${label}-logcat-full.txt" | cut -d: -f1 || true)"
  if [ -n "$exception_line" ]; then
    start_line=$((exception_line - 20))
    end_line=$((exception_line + 20))
    if [ "$start_line" -lt 1 ]; then start_line=1; fi
    sed -n "${start_line},${end_line}p" "$LOG_DIR/${label}-logcat-full.txt" > "$LOG_DIR/${label}-first-crash.txt"
    fatal_found="YES"
  else
    echo "No FATAL EXCEPTION, Fatal signal, or SIGSEGV marker found." > "$LOG_DIR/${label}-first-crash.txt"
  fi

  if grep -qE 'FATAL EXCEPTION|Fatal signal|SIGSEGV' "$LOG_DIR/${label}-launch-"*-logcat.txt "$LOG_DIR/${label}-pm-clear-logcat.txt"; then
    fatal_found="YES"
  fi
  if [ "$alive_count" -eq 3 ] && [ -n "$pid" ] && [ "$clear_launch_status" -eq 0 ] && [ "$clear_status" -eq 0 ] && [ "$evidence_status" -eq 0 ] && [ "$fatal_found" = "NO" ]; then
    result=PASS_STABLE_BASIC_PROCESS_CHECK
  else
    result=FAIL_OR_UNSTABLE
    OVERALL_STATUS=1
    adb shell dumpsys activity > "$LOG_DIR/${label}-dumpsys-activity.txt" 2>&1 || true
  fi
  {
    echo "stable_launches_out_of_3=$alive_count"
    echo "fatal_marker=$fatal_found"
    echo "wait_seconds_per_launch=15"
    echo "pm_clear_status=$clear_status"
    echo "evidence_status=$evidence_status"
    echo "result=$result"
  } | tee -a "$status"
}

run_smoke r8 artifacts/r8/app-release.apk
run_smoke no-minify artifacts/no-minify/app-smoke.apk
run_smoke impeller-off artifacts/impeller-off/collect-story-android-x86_64-impeller-off-smoke.apk
run_smoke impeller-on artifacts/impeller-on/collect-story-android-x86_64-impeller-on-smoke.apk

bash "$(dirname "$0")/android-smoke-verify.sh" smoke-logs "$API_LABEL" || OVERALL_STATUS=1

{
  echo "API=$API_LABEL"
  grep -hE '^result=' "$LOG_DIR/"*-status.txt 2>/dev/null || true
  echo "Overall status: $OVERALL_STATUS"
} | tee "$LOG_DIR/summary.txt" || OVERALL_STATUS=1
exit "$OVERALL_STATUS"
