#!/usr/bin/env zsh
# Sourced by every test file. Each test file runs in its own `zsh -f`.

typeset -g ROOT=${${(%):-%x}:A:h:h}
typeset -gi FAILURES=0

# Do not depend on the user's git config.
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

typeset -g TMP=$(mktemp -d "${TMPDIR:-/tmp}/zsh-gh-prompt-test.XXXXXX")
TMP=${TMP:A}
trap "rm -rf -- ${(q)TMP}" EXIT

source $ROOT/zsh-gh-prompt.zsh

assert_equal() {
  local expected=$1 actual=$2 message=$3
  if [[ $expected != $actual ]]; then
    print -u2 -r -- "FAIL: $message"
    print -u2 -r -- "  expected: ${(q+)expected}"
    print -u2 -r -- "  actual:   ${(q+)actual}"
    (( FAILURES++ ))
  fi
  return 0
}

# OSC 8 hyperlink as the plugin writes it in a prompt string.
link() {
  print -rn -- $'%{\e]8;;'"$1"$'\e\\%}'"$2"$'%{\e]8;;\e\\%}'
}

# Creates a git repository at $1 on branch $2 with remote origin $3.
make_repo() {
  command git init -q -b $2 $1
  command git -C $1 commit -q --allow-empty -m init
  [[ -z ${3-} ]] || command git -C $1 remote add origin $3
}

# Puts a fake `gh` first in PATH. It prints $FAKE_GH_OUT, writes $FAKE_GH_ERR
# to stderr, exits with $FAKE_GH_EXIT and logs its arguments to $TMP/gh.log.
fake_gh() {
  mkdir -p $TMP/bin
  print -r -- '#!/bin/sh
printf "%s\n" "$*" >> "'$TMP'/gh.log"
[ -n "$FAKE_GH_OUT" ] && printf "%s\n" "$FAKE_GH_OUT"
[ -n "$FAKE_GH_ERR" ] && printf "%s\n" "$FAKE_GH_ERR" >&2
exit ${FAKE_GH_EXIT:-0}' > $TMP/bin/gh
  chmod +x $TMP/bin/gh
  path=($TMP/bin $path)
  rehash
}

finish() {
  if (( FAILURES )); then
    print -u2 -- "$FAILURES assertion(s) failed in ${ZSH_ARGZERO:t}"
    exit 1
  fi
}
