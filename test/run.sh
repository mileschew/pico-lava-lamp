#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

PICO8="${PICO8:-/Applications/PICO-8.app/Contents/MacOS/pico8}"
if [ ! -x "$PICO8" ]; then
  echo "ERROR: pico8 binary not found or not executable at: $PICO8" >&2
  exit 1
fi

tmp_cart=".pico8_test_runner.p8"
trap 'rm -f "$tmp_cart"' EXIT

{
  echo "pico-8 cartridge // http://www.pico-8.com"
  echo "version 42"
  echo "__lua__"
  echo "#include src/config.lua"
  echo "#include src/physics.lua"
  echo "#include src/metaball.lua"
  echo "#include src/debug.lua"
  echo "#include test/test_harness.lua"
  for tf in $(ls test/test_*.lua | sort); do
    if [ "$tf" != "test/test_harness.lua" ]; then
      echo "#include $tf"
    fi
  done
  echo "finish_tests()"
} > "$tmp_cart"

mkdir -p /tmp/pico8_home

set +e
output=$("$PICO8" -home /tmp/pico8_home -x "$tmp_cart" 2>&1)
status=$?
set -e

if [ $status -ne 0 ] && echo "$output" | grep -qiE "unknown|unrecognized|invalid.*-home"; then
  set +e
  output=$("$PICO8" -x "$tmp_cart" 2>&1)
  status=$?
  set -e
fi

echo "$output"

if [ $status -ne 0 ]; then
  exit $status
fi
if echo "$output" | grep -q "FAIL:"; then
  exit 1
fi
if ! echo "$output" | grep -q "ALL TESTS PASSED"; then
  exit 1
fi
