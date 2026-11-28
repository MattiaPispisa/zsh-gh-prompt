#!/usr/bin/env zsh
source ${0:A:h}/test-helper.zsh

typeset -g R=https://github.com/o/r T=$'\t'
fake_gh

# --- the background job -----------------------------------------------------

make_repo $TMP/repo fix-login git@github.com:o/r.git
command git -C $TMP/repo config --add branch.fix-login.ghprompt-issue 7
command git -C $TMP/repo config --add branch.fix-login.ghprompt-issue ABC-3

FAKE_GH_OUT="pr 12 OPEN $R/pull/12
issue 4 $R/issues/4
issue 9 https://github.com/other/lib/issues/9" \
  _ghprompt_job $TMP/repo fix-login github.com/o/r 1 > $TMP/out
assert_equal "ok${T}12${T}OPEN${T}$R/pull/12${T}4=$R/issues/4 9=https://github.com/other/lib/issues/9${T}7 ABC-3" \
  "$(<$TMP/out)" "job: closed and linked issues"
_ghprompt_job $TMP/repo fix-login github.com/o/r 0 > $TMP/out
assert_equal "none${T}${T}${T}${T}${T}7 ABC-3" "$(<$TMP/out)" "job: linked issues without gh"

# --- rendering --------------------------------------------------------------

render() {
  local branch=$1 record=$2
  _ghprompt_cache_put "$R $branch" "$record" 0
  _ghprompt_render /w $branch $R
}

# The branch issue is not repeated.
render issues/4 "ok${T}12${T}OPEN${T}$R/pull/12${T}4=$R/issues/4${T}"
assert_equal '' "$GHPROMPT_ISSUES" "the branch issue is not repeated"
assert_equal "$GHPROMPT_PR" "$GHPROMPT_INFO" "info without issues"

render fix-login "ok${T}12${T}OPEN${T}$R/pull/12${T}4=$R/issues/4${T}"
assert_equal "→ $(link $R/issues/4 '#4')" "$GHPROMPT_ISSUES" "an issue closed by the pull request"
assert_equal "$GHPROMPT_PR $GHPROMPT_ISSUES" "$GHPROMPT_INFO" "info with issues"

# One by default, then +N; issues of another repository say which one.
typeset -g REC="ok${T}12${T}OPEN${T}$R/pull/12${T}4=$R/issues/4 9=https://github.com/other/lib/issues/9${T}7 4"
render fix-login $REC
assert_equal "→ $(link $R/issues/4 '#4') +2" "$GHPROMPT_ISSUES" "max 1 and the rest counted"
zstyle ':ghprompt:issues:*' max 0
render fix-login $REC
assert_equal "→ $(link $R/issues/4 '#4') $(link https://github.com/other/lib/issues/9 'other/lib#9') $(link $R/issues/7 '#7')" \
  "$GHPROMPT_ISSUES" "max 0 shows all, without duplicates"
zstyle ':ghprompt:issues:*' format '%F{244}(%i)%f'
render fix-login "none${T}${T}${T}${T}${T}ABC-3"
assert_equal "%F{244}($(link $R/issues/ABC-3 'ABC-3'))%f" "$GHPROMPT_ISSUES" "format, a linked key without a pull request"
assert_equal "$GHPROMPT_ISSUES" "$GHPROMPT_INFO" "info with issues only"
zstyle -d ':ghprompt:issues:*'

# A miss still shows the linked issues; an error record never reaches here.
render fix-login "miss${T}${T}${T}${T}${T}7"
assert_equal "→ $(link $R/issues/7 '#7')" "$GHPROMPT_ISSUES" "linked issue, no pull request"

zstyle ':ghprompt:issues:*' enabled no
render fix-login $REC
assert_equal '' "$GHPROMPT_ISSUES" "disabled"
zstyle -d ':ghprompt:issues:*'

# --- ghprompt_issue ---------------------------------------------------------

_ghprompt_data=() _ghprompt_due=()
cd $TMP/repo
_ghprompt_precmd
assert_equal "7${T}ABC-3" "${(pj:\t:)${(f)$(ghprompt_issue)}}" "prints the linked issues"
ghprompt_issue 21 22
assert_equal "21 22" "${(j: :)${(f)$(command git config --get-all branch.fix-login.ghprompt-issue)}}" "replaces them"
_ghprompt_precmd
assert_equal "→ $(link $R/issues/21 '#21') +1" "$GHPROMPT_ISSUES" "shown on the next prompt"
ghprompt_issue -d
_ghprompt_precmd
assert_equal '' "$GHPROMPT_ISSUES$(command git config --get-all branch.fix-login.ghprompt-issue)" "-d removes them"
ghprompt_issue 'a b' 2>/dev/null
assert_equal 1 $? "rejects an issue with spaces"
ghprompt_issue -x 2>/dev/null
assert_equal 1 $? "rejects an option-like issue"
cd $TMP
ghprompt_issue 2>/dev/null
assert_equal 1 $? "outside a branch"

finish
