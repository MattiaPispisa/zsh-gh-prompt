#!/usr/bin/env zsh
source ${0:A:h}/test-helper.zsh

typeset -g R=https://github.com/o/r K="https://github.com/o/r issues/5"
typeset -g T=$'\t'
fake_gh

# --- the background job -----------------------------------------------------

make_repo $TMP/repo issues/5

FAKE_GH_OUT="pr 12 OPEN $R/pull/12" _ghprompt_job $TMP/repo issues/5 github.com/o/r 1 > $TMP/out
assert_equal "ok${T}12${T}OPEN${T}$R/pull/12${T}${T}" "$(<$TMP/out)" "job: a pull request"
assert_equal "pr list --repo github.com/o/r --head issues/5 --state all --limit 1" \
  "${$(<$TMP/gh.log)%% --json*}" "job: gh arguments"

FAKE_GH_OUT= _ghprompt_job $TMP/repo issues/5 github.com/o/r 1 > $TMP/out
assert_equal "miss${T}${T}${T}${T}${T}" "$(<$TMP/out)" "job: no pull request"

FAKE_GH_EXIT=1 FAKE_GH_ERR=$'HTTP 502\nBad gateway' _ghprompt_job $TMP/repo issues/5 github.com/o/r 1 > $TMP/out
assert_equal "error${T}HTTP 502 Bad gateway" "$(<$TMP/out)" "job: an error, on one line"

rm $TMP/gh.log
_ghprompt_job $TMP/repo issues/5 github.com/o/r 0 > $TMP/out
assert_equal "none${T}${T}${T}${T}${T}" "$(<$TMP/out)" "job: pull request not asked"
[[ ! -e $TMP/gh.log ]]
assert_equal 0 $? "job: no gh call when not asked"

# --- the cache --------------------------------------------------------------

ttl_of() { print -r -- $(( _ghprompt_due[$K] - EPOCHSECONDS )) }

_ghprompt_store $K /w "ok${T}12${T}OPEN${T}$R/pull/12"
assert_equal 60 "$(ttl_of)" "ok: default ttl"
zstyle ':ghprompt:pr:*' ttl 120
zstyle ':ghprompt:pr:*' miss-ttl 600
_ghprompt_store $K /w "ok${T}12${T}OPEN${T}$R/pull/12"
assert_equal 120 "$(ttl_of)" "ok: ttl style"

# An error keeps the last record and retries sooner, then backs off.
_ghprompt_store $K /w "error${T}HTTP 502"
assert_equal "ok${T}12${T}OPEN${T}$R/pull/12" "$_ghprompt_data[$K]" "error keeps the record"
assert_equal 5 "$(ttl_of)" "first retry"
_ghprompt_store $K /w "error${T}HTTP 502"
assert_equal 10 "$(ttl_of)" "second retry"
repeat 10 _ghprompt_store $K /w "error${T}HTTP 502"
assert_equal 120 "$(ttl_of)" "retries stop growing at ttl"
assert_equal 'HTTP 502' "$_ghprompt_error[$K]" "last error"

_ghprompt_store $K /w miss
assert_equal 600 "$(ttl_of)" "miss: miss-ttl"
assert_equal 0 "$_ghprompt_errors[$K]" "a success resets the errors"
zstyle -d ':ghprompt:pr:*'

# --- rendering --------------------------------------------------------------

render() {
  _ghprompt_cache_put $K "$1" 0
  _ghprompt_render /w issues/5 $R
}

render "ok${T}12${T}OPEN${T}$R/pull/12"
assert_equal "%F{76}$(link $R/pull/12 '#12') open%f" "$GHPROMPT_PR" "open"
assert_equal "$GHPROMPT_PR" "$GHPROMPT_INFO" "info holds the pull request"
assert_equal "12 open $R/pull/12" "$GHPROMPT_PR_NUMBER $GHPROMPT_PR_STATE $GHPROMPT_PR_URL" "raw fields"
render "ok${T}3${T}DRAFT${T}$R/pull/3"
assert_equal "%F{244}$(link $R/pull/3 '#3') draft%f" "$GHPROMPT_PR" "draft"
render "ok${T}3${T}MERGED${T}$R/pull/3"
assert_equal "%F{141}$(link $R/pull/3 '#3') merged%f" "$GHPROMPT_PR" "merged"
render "ok${T}3${T}CLOSED${T}$R/pull/3"
assert_equal "%F{196}$(link $R/pull/3 '#3') closed%f" "$GHPROMPT_PR" "closed"
render miss
assert_equal '' "$GHPROMPT_PR$GHPROMPT_INFO$GHPROMPT_PR_NUMBER" "no pull request"

# Colors, labels and format.
zstyle ':ghprompt:pr:*' colors open green
zstyle ':ghprompt:pr:*' states open '' merged '✔'
render "ok${T}3${T}OPEN${T}$R/pull/3"
assert_equal "%F{green}$(link $R/pull/3 '#3') %f" "$GHPROMPT_PR" "colors and an empty label"
render "ok${T}3${T}MERGED${T}$R/pull/3"
assert_equal "%F{141}$(link $R/pull/3 '#3') ✔%f" "$GHPROMPT_PR" "defaults for the other colors"
zstyle ':ghprompt:pr:*' format 'PR %n (%s) %u'
assert_equal "PR 3 (✔) $R/pull/3" "$(render "ok${T}3${T}MERGED${T}$R/pull/3"; print -r -- $GHPROMPT_PR)" "format"
zstyle -d ':ghprompt:pr:*'

zstyle ':ghprompt:pr:*' enabled no
render "ok${T}3${T}OPEN${T}$R/pull/3"
assert_equal '' "$GHPROMPT_PR" "disabled"
zstyle -d ':ghprompt:pr:*'

# --- fetch triggers ---------------------------------------------------------

_ghprompt_repos=(x y) _ghprompt_due=($K 999)
_ghprompt_preexec 'gp' 'git push origin main' 'git push origin main'
assert_equal 00 "$#_ghprompt_due$#_ghprompt_repos" "git push refreshes"
for cmd in 'gh pr create --fill' 'make && gh pr merge' 'git remote set-url origin x'; do
  _ghprompt_due=($K 999)
  _ghprompt_preexec $cmd $cmd $cmd
  assert_equal 0 $#_ghprompt_due "refresh after: $cmd"
done
for cmd in 'git status' 'ls gh' 'echo git pushy' 'ghpr'; do
  _ghprompt_due=($K 999)
  _ghprompt_preexec $cmd $cmd $cmd
  assert_equal 1 $#_ghprompt_due "no refresh after: $cmd"
done

finish
