#!/usr/bin/env zsh
# Runs every tests/test_*.zsh in a clean `zsh -f`. Exits non-zero on a failure.

cd -- ${0:A:h}
local file failed=0
for file in test_*.zsh; do
  if zsh -f $file; then
    print -r -- "ok   $file"
  else
    print -r -- "FAIL $file"
    failed=1
  fi
done
exit $failed
