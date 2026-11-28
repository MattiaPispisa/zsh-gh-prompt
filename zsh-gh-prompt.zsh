# zsh-gh-prompt: GitHub issue links and pull request state in the zsh prompt.
# https://github.com/MattiaPispisa/zsh-gh-prompt — MIT License

zmodload zsh/datetime
autoload -Uz add-zsh-hook

typeset -g _ghprompt_root=${${(%):-%x}:A:h}

# workdir -> web URL of the repository (empty: the remote is not a host).
typeset -gA _ghprompt_repos

# State of the current prompt.
typeset -g _ghprompt_workdir= _ghprompt_branch= _ghprompt_repo=
# The match of the issue pattern in the branch: (escaped, escaped and linked, raw).
typeset -ga _ghprompt_ctx
typeset -g _ghprompt_branch_url=

typeset -g GHPROMPT_BRANCH=

# Splits a git remote URL. reply=(scheme host repo-path); fails when the
# remote is a local path or an unknown form.
_ghprompt_parse_remote() {
  emulate -L zsh -o extended_glob
  local url=$1 scheme= host= repo_path=
  reply=()
  if [[ $url == (#b)([a-z0-9+.-]##)://([^/]##)(/*) ]]; then
    scheme=$match[1] host=${match[2]##*@} repo_path=$match[3]
    [[ $scheme == file ]] && return 1
  elif [[ $url != *://* && $url == (#b)([^/:]##):(*) ]]; then
    # scp-like: [user@]host:owner/repo
    host=${match[1]##*@} repo_path=$match[2]
  else
    return 1
  fi
  repo_path=${${${repo_path#/}%/}%.git}
  [[ -n $host && $repo_path == ?*/?* ]] || return 1
  reply=("$scheme" "$host" "$repo_path")
}

# REPLY = web URL of the repository behind remote URL $2, for workdir $1.
_ghprompt_web_url() {
  emulate -L zsh
  REPLY=
  _ghprompt_parse_remote $2 || return 1
  local scheme=$reply[1] host=$reply[2] repo_path=$reply[3] base
  local -a hosts
  local -A map
  if zstyle -a ":ghprompt:repo:$1" hosts hosts && (( $#hosts % 2 == 0 )); then
    map=($hosts)
  fi
  base=${map[$host]:-${map[${host%:*}]}}
  if [[ -z $base ]]; then
    # An ssh port is not the web port: keep it only for http remotes.
    if [[ $scheme == http(|s) ]]; then
      base=$scheme://$host
    else
      base=https://${host%:*}
    fi
  fi
  REPLY=${base%/}/$repo_path
}

# REPLY = web URL of the repository in workdir $1, cached per workdir.
_ghprompt_repo_url() {
  emulate -L zsh
  if (( ! ${+_ghprompt_repos[$1]} )); then
    local remote url
    zstyle -s ":ghprompt:repo:$1" remote remote || remote=origin
    url=$(GIT_OPTIONAL_LOCKS=0 command git -C $1 remote get-url $remote 2>/dev/null)
    _ghprompt_web_url $1 "$url"
    _ghprompt_repos[$1]=$REPLY
  fi
  REPLY=$_ghprompt_repos[$1]
}

# REPLY = prompt text $2 as an OSC 8 hyperlink to URL $1.
_ghprompt_link() {
  if zstyle -T ":ghprompt:hyperlinks:$_ghprompt_workdir" enabled; then
    REPLY=$'%{\e]8;;'"${1//\%/%%}"$'\e\\%}'"$2"$'%{\e]8;;\e\\%}'
  else
    REPLY=$2
  fi
}

# REPLY = URL of issue $3 of repository $2, for workdir $1. Fails when the
# URL needs the repository and there is none.
_ghprompt_issue_url() {
  local template
  REPLY=
  zstyle -s ":ghprompt:issue-link:$1" url template || template='%r/issues/%n'
  [[ -n $2 || $template != *%r* ]] || return 1
  zformat -f REPLY $template "r:$2" "n:$3"
}

# Sets GHPROMPT_BRANCH: branch $2 of workdir $1 with the issue number linked.
_ghprompt_branch_link() {
  emulate -L zsh
  local workdir=$1 branch=$2 repo=$3
  local MATCH MBEGIN MEND
  local -a match mbegin mend
  GHPROMPT_BRANCH=${branch//\%/%%}
  _ghprompt_ctx=()
  _ghprompt_branch_url=
  zstyle -T ":ghprompt:issue-link:$workdir" enabled || return 0
  local pattern group
  zstyle -s ":ghprompt:issue-link:$workdir" pattern pattern \
    || pattern='(^|[/_#-])([0-9]+)([/_-]|$)'
  zstyle -s ":ghprompt:issue-link:$workdir" group group || group=2
  [[ $branch =~ $pattern ]] || return 0
  local num=$match[group] b=$mbegin[group] e=$mend[group]
  [[ -n $num ]] || return 0
  _ghprompt_issue_url $workdir "$repo" $num || return 0
  _ghprompt_branch_url=$REPLY
  _ghprompt_link $REPLY ${num//\%/%%}
  local linked=$REPLY
  local pre=$branch[1,b-1] post=$branch[e+1,-1]
  GHPROMPT_BRANCH=${pre//\%/%%}$linked${post//\%/%%}
  pre=$branch[MBEGIN,b-1] post=$branch[e+1,MEND]
  _ghprompt_ctx=(${MATCH//\%/%%} ${pre//\%/%%}$linked${post//\%/%%} $MATCH)
}

_ghprompt_render() {
  emulate -L zsh
  _ghprompt_branch_link $1 $2 "$3"
}

_ghprompt_clear() {
  _ghprompt_workdir= _ghprompt_branch= _ghprompt_repo=
  _ghprompt_ctx=() _ghprompt_branch_url=
  GHPROMPT_BRANCH=
}

# Shows GitHub data for branch $2 of the repository in workdir $1.
_ghprompt_update() {
  emulate -L zsh
  _ghprompt_repo_url $1
  _ghprompt_workdir=$1 _ghprompt_branch=$2 _ghprompt_repo=$REPLY
  _ghprompt_render $1 $2 "$_ghprompt_repo"
}

_ghprompt_precmd() {
  emulate -L zsh
  local -a info
  info=("${(@f)$(GIT_OPTIONAL_LOCKS=0 command git rev-parse --show-toplevel --abbrev-ref HEAD 2>/dev/null)}")
  if (( $#info != 2 )) || [[ -z $info[1] || $info[2] == HEAD ]]; then
    _ghprompt_clear
    return
  fi
  _ghprompt_update $info[1] $info[2]
}

# Forgets the cached remotes: the next prompt reads them again.
ghprompt_refresh() {
  _ghprompt_repos=()
}

add-zsh-hook precmd _ghprompt_precmd
