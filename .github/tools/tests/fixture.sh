#!/bin/sh
# Minimal fixture for compatibility-provider infrastructure tests.
set -eu
mode=${SCRIPTSBOX_FIXTURE_MODE:-pass}
case "$mode" in
  pass) echo "FIXTURE=PASS"; exit 0 ;;
  fail) echo "FIXTURE=FAIL"; exit 3 ;;
  term) trap '' TERM; echo "FIXTURE=TERM_IGNORED"; i=0; while [ "$i" -lt 600 ]; do sleep 1; i=$((i+1)); done ;;
  hang) echo "FIXTURE=HANG"; sleep 600 ;;
  kill-parent) echo "FIXTURE=KILL_PARENT"; kill -KILL "$PPID" ;;
  *) exit 2 ;;
esac