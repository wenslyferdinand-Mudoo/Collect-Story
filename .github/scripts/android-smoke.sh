#!/usr/bin/env bash
set -u

mkdir -p smoke-logs

PACKAGE="com.wensly.collectstory"
OVERALL_STATUS=0

run_smoke() {
  local label="$1"
  local apk="$2"
  local status_file="smoke-logs/${label}-status.txt"
  local launch_file="smoke-logs/${label}-launch.txt"
  local full_log="smoke-logs/${label}-logcat-full.txt"
  local filtered_log="smoke-logs/${label}-logcat-filtered.txt"
  local exception_log="smoke-logs/${label}-first-exception.txt"
  local install_status=0
  local launch_status=0
  local pid=""
  local exception_line=""
  local start_line=1
  local end_line=1
  local fatal_found="NO"

  : > "$status_file"
  echo "APK=$apk" | tee -a "$status_file"
  echo "===== Uninstall existing $PACKAGE =====" | tee -a "$status_file"
  adb uninstall "$PACKAGE" 2>&1 | tee -a "$status_file" || true

  echo "===== Install $label APK =====" | tee -a "$status_file"
  adb install -r "$apk" 2>&1 | tee -a "$status_file"
  install_status=${PIPESTATUS[0]}
  echo "install_status=$install_status" | tee -a "$status_file"

  if [ "$install_status" -eq 0 ]; then
    adb logcat -c
    adb shell monkey -p "$PACKAGE" -c android.intent.category.LAUNCHER 1 2>&1 | tee "$launch_file"
    launch_status=${PIPESTATUS[0]}
    echo "launch_status=$launch_status" | tee -a "$status_file"
    sleep 25
    pid="$(adb shell pidof "$PACKAGE" 2>/dev/null | tr -d '\r' || true)"
  else
    echo "launch_status=NOT_ATTEMPTED_INSTALL_FAILED" | tee -a "$status_file"
    printf 'Install failed; launch was not attempted.\n' > "$launch_file"
  fi

  adb logcat -d > "$full_log" 2>&1 || true
  grep -E -i -C 40 'FATAL EXCEPTION|AndroidRuntime|Fatal signal|libc|Flutter|DEBUG' "$full_log" > "$filtered_log" || true

  exception_line="$(grep -n -m 1 -E 'FATAL EXCEPTION|AndroidRuntime|Fatal signal' "$full_log" | cut -d: -f1 || true)"
  if [ -n "$exception_line" ]; then
    start_line=$((exception_line - 20))
    end_line=$((exception_line + 20))
    if [ "$start_line" -lt 1 ]; then start_line=1; fi
    sed -n "${start_line},${end_line}p" "$full_log" > "$exception_log"
    fatal_found="YES"
  else
    printf 'No FATAL EXCEPTION, AndroidRuntime, or Fatal signal marker found in captured logcat.\n' > "$exception_log"
  fi

  {
    echo "pid=${pid:-<empty>}"
    echo "fatal_marker=$fatal_found"
    echo "wait_seconds=25"
  } | tee -a "$status_file"

  if [ "$install_status" -ne 0 ] || [ "$launch_status" -ne 0 ] || [ -z "$pid" ] || [ "$fatal_found" = "YES" ]; then
    echo "result=FAIL" | tee -a "$status_file"
    echo "===== dumpsys activity after $label failure =====" > "smoke-logs/${label}-dumpsys-activity.txt"
    adb shell dumpsys activity >> "smoke-logs/${label}-dumpsys-activity.txt" 2>&1 || true
    OVERALL_STATUS=1
  else
    echo "result=PASS_APP_ALIVE_AFTER_25_SECONDS" | tee -a "$status_file"
  fi
}

run_smoke r8 artifacts/r8/app-release.apk
run_smoke no-minify artifacts/no-minify/app-smoke.apk

{
  echo "R8 status: $(grep -E '^result=' smoke-logs/r8-status.txt | tail -1 || echo NOT_RECORDED)"
  echo "No-minify status: $(grep -E '^result=' smoke-logs/no-minify-status.txt | tail -1 || echo NOT_RECORDED)"
  echo "Overall status: $OVERALL_STATUS"
} | tee smoke-logs/summary.txt

exit "$OVERALL_STATUS"
