#!/usr/bin/env zsh
source ${0:A:h}/test-helper.zsh

check() {
  local remote=$1 expected=$2
  _ghprompt_web_url /w "$remote"
  assert_equal "$expected" "$REPLY" "web URL of $remote"
}

check git@github.com:owner/repo.git     https://github.com/owner/repo
check git@github.com:owner/repo         https://github.com/owner/repo
check https://github.com/owner/repo.git https://github.com/owner/repo
check https://user:token@github.com/owner/repo https://github.com/owner/repo
check https://github.com/owner/repo/    https://github.com/owner/repo
check ssh://git@github.com/owner/repo   https://github.com/owner/repo
# An ssh port is not the web port.
check ssh://git@git.example.com:2222/owner/repo https://git.example.com/owner/repo
# An http port is.
check http://git.example.com:8080/owner/repo http://git.example.com:8080/owner/repo
check git+ssh://git@github.com/owner/repo https://github.com/owner/repo

# Local paths and unknown forms have no web URL.
check /srv/git/repo.git ''
check ./repo ''
check file:///srv/git/owner/repo ''
check github.com:repo ''
check '' ''

# The hosts map wins, by host with port first, then by host.
zstyle ':ghprompt:repo:*' hosts \
  github-work https://github.com \
  git.example.com:2222 https://github.example.com/ \
  ghe.internal https://ghe.example.com
check git@github-work:owner/repo.git https://github.com/owner/repo
check ssh://git@git.example.com:2222/owner/repo https://github.example.com/owner/repo
check ssh://git@ghe.internal:22/owner/repo https://ghe.example.com/owner/repo
zstyle -d ':ghprompt:repo:*' hosts

# The remote comes from the `remote` style, origin by default, cached per workdir.
make_repo $TMP/fork main git@github.com:me/repo.git
command git -C $TMP/fork remote add upstream https://github.com/them/repo
_ghprompt_repo_url $TMP/fork
assert_equal https://github.com/me/repo $REPLY "origin by default"
zstyle ":ghprompt:repo:$TMP/fork" remote upstream
_ghprompt_repo_url $TMP/fork
assert_equal https://github.com/me/repo $REPLY "cached until refresh"
ghprompt_refresh
_ghprompt_repo_url $TMP/fork
assert_equal https://github.com/them/repo $REPLY "remote style"

finish
