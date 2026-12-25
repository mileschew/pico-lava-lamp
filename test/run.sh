#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

PICO8="${PICO8:-/Applications/PICO-8.app/Contents/MacOS/pico8}"
if [ ! -x "$PICO8" ]; then
  echo "ERROR: pico8 binary not found or not executable at: $PICO8" >&2
  exit 1
fi

TIMEOUT_SECS="${PICO8_TEST_TIMEOUT:-30}"
tmp_cart=".pico8_test_runner.p8"
tmp_out="/tmp/pico8_test_out_$$.txt"
trap 'rm -f "$tmp_cart" "$tmp_out"' EXIT

mkdir -p /tmp/pico8_home

run_with_timeout() {
  local out_file="$1"
  shift
  "$@" > "$out_file" 2>&1 &
  local pid=$!
  local ticks=$((TIMEOUT_SECS * 5))
  local elapsed=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$elapsed" -ge "$ticks" ]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    sleep 0.2
    elapsed=$((elapsed + 1))
  done
  wait "$pid"
}

run_suite() {
  local tf="$1"
  {
    echo "pico-8 cartridge // http://www.pico-8.com"
    echo "version 42"
    echo "__lua__"
    echo "#include src/config.lua"
    echo "#include src/physics.lua"
    case "$tf" in
      *metaball*)
        echo "#include src/metaball.lua"
        echo "#include test/metaball_helpers.lua"
        ;;
    esac
    case "$tf" in
      *debug*|*render*)
        echo "#include src/debug.lua"
        ;;
    esac
    echo "#include test/test_harness.lua"
    echo "#include $tf"
    echo "finish_tests()"
  } > "$tmp_cart"

  echo "=== Running $tf ==="
  set +e
  run_with_timeout "$tmp_out" "$PICO8" -home /tmp/pico8_home -x "$tmp_cart"
  local status=$?
  set -e

  local output
  output=$(cat "$tmp_out")
  if [ "$status" -ne 0 ] && [ "$status" -ne 124 ] && echo "$output" | grep -qiE "unknown|unrecognized|invalid.*-home"; then
    set +e
    run_with_timeout "$tmp_out" "$PICO8" -x "$tmp_cart"
    status=$?
    set -e
    output=$(cat "$tmp_out")
  fi

  echo "$output"

  local summary_line
  summary_line=$(echo "$output" | tr -d '\r' | grep "^SUMMARY:" | tail -n 1 || true)
  if [ -n "$summary_line" ]; then
    local p f
    p=$(echo "$summary_line" | sed -E 's/^SUMMARY: ([0-9]+) passed, ([0-9]+) failed$/\1/')
    f=$(echo "$summary_line" | sed -E 's/^SUMMARY: ([0-9]+) passed, ([0-9]+) failed$/\2/')
    total_passed=$((total_passed + p))
    total_failed=$((total_failed + f))
  fi

  if [ "$status" -eq 124 ]; then
    echo "ERROR: $tf timed out after ${TIMEOUT_SECS}s" >&2
    return 1
  fi
  if [ "$status" -ne 0 ]; then
    return "$status"
  fi
  if echo "$output" | grep -q "FAIL:"; then
    return 1
  fi
  if ! echo "$output" | grep -q "ALL TESTS PASSED"; then
    return 1
  fi
}

total_passed=0
total_failed=0
suite_failed=0

for tf in $(ls test/test_*.lua | sort); do
  if [ "$tf" != "test/test_harness.lua" ]; then
    if ! run_suite "$tf"; then
      suite_failed=1
    fi
  fi
done

echo "TOTAL SUMMARY: $total_passed passed, $total_failed failed"
if [ "$suite_failed" -ne 0 ] || [ "$total_failed" -ne 0 ] || [ "$total_passed" -eq 0 ]; then
  echo "TESTS FAILED"
  exit 1
fi
echo "ALL TESTS PASSED"
