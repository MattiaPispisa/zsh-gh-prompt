#!/usr/bin/env zsh
# End to end: an interactive zsh in a pseudo-terminal fetches in the
# background and redraws the prompt.
source ${0:A:h}/test-helper.zsh
zmodload zsh/zpty

fake_gh
make_repo $TMP/repo issues/5 git@github.com:o/r.git
export FAKE_GH_OUT="pr 12 OPEN https://github.com/o/r/pull/12" PATH

typeset -g OUT=

# Reads the terminal until its output matches pattern $1, for 5 seconds at most.
wait_for() {
  local chunk
  local -F deadline=$(( EPOCHREALTIME + 5 ))
  while (( EPOCHREALTIME < deadline )); do
    while zpty -rt shell chunk 2>/dev/null; do OUT+=$chunk; done
    [[ $OUT == $~1 ]] && return 0
    sleep 0.05
  done
  return 1
}

zpty shell zsh -f -i
zpty -w shell "source ${(q)ROOT}/zsh-gh-prompt.zsh; setopt prompt_subst; PROMPT='<\${GHPROMPT_INFO}>'; cd ${(q)TMP}/repo"

# The redrawn prompt: color 76, the number linked to the pull request.
wait_for $'*<\e\\[38;5;76m\e\\]8;;https://github.com/o/r/pull/12\e\\\\\\#12\e\\]8;;\e\\\\ open*' \
  || assert_equal 'the pull request in the prompt' "${(q+)OUT}" "background fetch and redraw"

# More prompts inside the ttl read the cache.
zpty -w shell 'true'
zpty -w shell 'print -r -- end''-of-test'
wait_for '*end-of-test*' || assert_equal end-of-test "${(q+)OUT}" "second prompt"
assert_equal 1 "${$(wc -l < $TMP/gh.log)// /}" "one gh call inside the ttl"
zpty -d shell

finish
