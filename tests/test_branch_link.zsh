#!/usr/bin/env zsh
source ${0:A:h}/test-helper.zsh

typeset -g R=https://github.com/o/r

check() {
  local branch=$1 expected=$2
  _ghprompt_branch_link /w "$branch" $R
  assert_equal "$expected" "$GHPROMPT_BRANCH" "branch $branch"
}

check issues/234   "issues/$(link $R/issues/234 234)"
check feat/12-x    "feat/$(link $R/issues/12 12)-x"
check 99-fix       "$(link $R/issues/99 99)-fix"
check fix_7        "fix_$(link $R/issues/7 7)"
check gh#5         "gh#$(link $R/issues/5 5)"
check main         main
check v2-fix       v2-fix
check deps/1.2.3   deps/1.2.3
# `%` is a prompt escape: the branch text keeps it literal.
check 'a%b/3'      "a%%b/$(link $R/issues/3 3)"

# The match context lets an integration link the number in its own text.
_ghprompt_branch_link /w feat/12-x $R
assert_equal '/12-' "$_ghprompt_ctx[1]" "context, escaped"
assert_equal "/$(link $R/issues/12 12)-" "$_ghprompt_ctx[2]" "context, linked"
assert_equal $R/issues/12 $_ghprompt_branch_url "branch issue URL"
_ghprompt_branch_link /w main $R
assert_equal 0 $#_ghprompt_ctx "no context without a number"

# A custom pattern, capture group and URL: a Jira key.
zstyle ':ghprompt:issue-link:*' pattern '(^|/)([A-Z]+-[0-9]+)'
zstyle ':ghprompt:issue-link:*' url 'https://jira.example.com/browse/%n'
check feat/ABC-42-login "feat/$(link https://jira.example.com/browse/ABC-42 ABC-42)-login"
zstyle ':ghprompt:issue-link:*' pattern '#([0-9]+)'
zstyle ':ghprompt:issue-link:*' group 1
zstyle -d ':ghprompt:issue-link:*' url
check 'fix#8' "fix#$(link $R/issues/8 8)"
zstyle -d ':ghprompt:issue-link:*'

# Without a repository the default URL cannot be built; a URL without %r can.
_ghprompt_branch_link /w issues/3 ''
assert_equal issues/3 $GHPROMPT_BRANCH "no repository"
zstyle ':ghprompt:issue-link:*' url 'https://tracker.example.com/%n'
_ghprompt_branch_link /w issues/3 ''
assert_equal "issues/$(link https://tracker.example.com/3 3)" $GHPROMPT_BRANCH "URL without %r"
zstyle -d ':ghprompt:issue-link:*'

# Disabled per workdir.
zstyle ':ghprompt:issue-link:/w' enabled no
check issues/234 issues/234
zstyle -d ':ghprompt:issue-link:/w'

# Hyperlinks off: plain text.
zstyle ':ghprompt:hyperlinks:*' enabled no
_ghprompt_workdir=/w
check issues/234 issues/234
zstyle -d ':ghprompt:hyperlinks:*'

# The precmd hook reads the branch of the current directory.
make_repo $TMP/repo issues/77 git@github.com:o/r.git
cd $TMP/repo
_ghprompt_precmd
assert_equal "issues/$(link $R/issues/77 77)" $GHPROMPT_BRANCH "precmd in a repository"
assert_equal $TMP/repo $_ghprompt_workdir "precmd workdir"
command git checkout -q --detach
_ghprompt_precmd
assert_equal '' "$GHPROMPT_BRANCH$_ghprompt_workdir" "detached HEAD clears"
cd $TMP
_ghprompt_precmd
assert_equal '' "$GHPROMPT_BRANCH" "outside a repository"

finish
