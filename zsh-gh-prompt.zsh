# zsh-gh-prompt: GitHub issue links and pull request state in the zsh prompt.
# MIT License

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

# Cache, per "repository branch" key: the record of the last fetch and when
# the next fetch is due. Errors keep the last good record.
typeset -gA _ghprompt_data _ghprompt_due _ghprompt_errors _ghprompt_error
# The fetch in flight.
typeset -gi _ghprompt_fd=0 _ghprompt_fd_started=0
typeset -g _ghprompt_fd_key= _ghprompt_fd_workdir=

typeset -g GHPROMPT_BRANCH= GHPROMPT_PR= GHPROMPT_INFO=
typeset -g GHPROMPT_PR_NUMBER= GHPROMPT_PR_STATE= GHPROMPT_PR_URL=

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
    map=("${hosts[@]}")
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

_ghprompt_cache_get() {
  REPLY=${_ghprompt_data[$1]-}
}

# Stores record $2 for key $1, with the next fetch due at time $3.
_ghprompt_cache_put() {
  _ghprompt_data[$1]=$2
  _ghprompt_due[$1]=$3
}

# Sets the GHPROMPT_PR* parameters from the cached record of key $2.
_ghprompt_render_pr() {
  emulate -L zsh
  local workdir=$1
  GHPROMPT_PR= GHPROMPT_PR_NUMBER= GHPROMPT_PR_STATE= GHPROMPT_PR_URL=
  zstyle -T ":ghprompt:pr:$workdir" enabled || return 0
  _ghprompt_cache_get $2
  local -a rec=("${(@ps:\t:)REPLY}")
  [[ $rec[1] == ok ]] || return 0
  GHPROMPT_PR_NUMBER=$rec[2] GHPROMPT_PR_STATE=${(L)rec[3]} GHPROMPT_PR_URL=$rec[4]

  local -a list
  local -A colors labels
  colors=(open 76 draft 244 merged 141 closed 196)
  zstyle -a ":ghprompt:pr:$workdir" colors list && (( $#list % 2 == 0 )) && colors+=("${list[@]}")
  zstyle -a ":ghprompt:pr:$workdir" states list && (( $#list % 2 == 0 )) && labels=("${list[@]}")
  local format label=$GHPROMPT_PR_STATE
  (( ${+labels[$label]} )) && label=$labels[$label]
  zstyle -s ":ghprompt:pr:$workdir" format format || format='%F{%c}%p %s%f'

  _ghprompt_link $GHPROMPT_PR_URL "#$GHPROMPT_PR_NUMBER"
  zformat -f GHPROMPT_PR $format "p:$REPLY" "n:$GHPROMPT_PR_NUMBER" \
    "s:$label" "c:${colors[$GHPROMPT_PR_STATE]:-default}" "u:${GHPROMPT_PR_URL//\%/%%}"
}

_ghprompt_render() {
  emulate -L zsh
  _ghprompt_branch_link $1 $2 "$3"
  _ghprompt_render_pr $1 "$3 $2"
  local -a parts=($GHPROMPT_PR)
  GHPROMPT_INFO=${(j: :)parts}
}

_ghprompt_clear() {
  _ghprompt_workdir= _ghprompt_branch= _ghprompt_repo=
  _ghprompt_ctx=() _ghprompt_branch_url=
  GHPROMPT_BRANCH= GHPROMPT_PR= GHPROMPT_INFO=
  GHPROMPT_PR_NUMBER= GHPROMPT_PR_STATE= GHPROMPT_PR_URL=
}

# Prints one tab-separated record for branch $2 of repository $3
# (host/owner/repo): "ok number state url", "miss" when the branch has no
# pull request, or "error message".
_ghprompt_job() {
  emulate -L zsh
  local branch=$2 repo=$3 out line
  local -a rec=(miss)
  if out=$(GH_NO_UPDATE_NOTIFIER=1 GH_PROMPT_DISABLED=1 GH_SPINNER_DISABLED=1 \
      command gh pr list --repo $repo --head $branch --state all --limit 1 \
      --json number,state,isDraft,url \
      --jq '.[0] // empty | "pr \(.number) \(if .isDraft then "DRAFT" else .state end) \(.url)"' \
      2>&1); then
    for line in ${(f)out}; do
      [[ $line == pr\ * ]] && rec=(ok ${${=line}[2,4]})
    done
  else
    rec=(error "${${out//[[:cntrl:]]/ }[1,200]}")
  fi
  print -r -- ${(pj:\t:)rec}
}

# Stores record $3 of key $1 (workdir $2) and sets when the next fetch is due.
_ghprompt_store() {
  emulate -L zsh
  local key=$1 workdir=$2 ttl miss_ttl
  local -a rec=("${(@ps:\t:)3}")
  zstyle -s ":ghprompt:pr:$workdir" ttl ttl || ttl=60
  zstyle -s ":ghprompt:pr:$workdir" miss-ttl miss_ttl || miss_ttl=$ttl
  case $rec[1] in
    (ok)
      _ghprompt_errors[$key]=0
      _ghprompt_cache_put $key $3 $(( EPOCHSECONDS + ttl ))
      ;;
    (miss)
      _ghprompt_errors[$key]=0
      _ghprompt_cache_put $key $3 $(( EPOCHSECONDS + miss_ttl ))
      ;;
    (*)
      # Keep the last good record. Retry after 5, 10, 20… seconds, up to ttl.
      local -i n=$(( ${_ghprompt_errors[$key]:-0} + 1 ))
      local -i wait=$(( 5 << (n > 6 ? 5 : n - 1) ))
      (( wait > ttl )) && wait=$ttl
      _ghprompt_errors[$key]=$n
      _ghprompt_error[$key]=${rec[2]-}
      _ghprompt_due[$key]=$(( EPOCHSECONDS + wait ))
      ;;
  esac
}

_ghprompt_close() {
  zle -F $_ghprompt_fd 2>/dev/null
  exec {_ghprompt_fd}<&-
  _ghprompt_fd=0
}

# Starts a fetch for branch $2 of workdir $1 when one is due. One at a time.
_ghprompt_fetch() {
  emulate -L zsh
  local workdir=$1 branch=$2 repo=$3 key="$3 $2"
  [[ -o zle && -n $repo ]] && (( $+commands[gh] )) || return 0
  zstyle -T ":ghprompt:pr:$workdir" enabled || return 0
  if (( _ghprompt_fd )); then
    local timeout
    zstyle -s ":ghprompt:pr:$workdir" timeout timeout || timeout=30
    (( EPOCHSECONDS - _ghprompt_fd_started < timeout )) && return 0
    _ghprompt_close
    _ghprompt_store $_ghprompt_fd_key $_ghprompt_fd_workdir $'error\ttimeout'
  fi
  (( EPOCHSECONDS >= ${_ghprompt_due[$key]:-0} )) || return 0
  _ghprompt_fd_key=$key _ghprompt_fd_workdir=$workdir _ghprompt_fd_started=$EPOCHSECONDS
  exec {_ghprompt_fd}< <(_ghprompt_job $workdir $branch ${repo#*://})
  zle -F $_ghprompt_fd _ghprompt_on_ready
}

# Reads the record of the fetch on fd $1 and renders the prompt again.
_ghprompt_receive() {
  emulate -L zsh
  local line=
  IFS= read -r -u $1 line
  _ghprompt_close
  [[ -n $line ]] || line=$'error\tno output'
  _ghprompt_store $_ghprompt_fd_key $_ghprompt_fd_workdir $line
  [[ -z $_ghprompt_workdir ]] || _ghprompt_render $_ghprompt_workdir $_ghprompt_branch "$_ghprompt_repo"
}

# zle -F handler. reset-prompt runs with the options of the user: the prompt
# may need prompt_subst.
_ghprompt_on_ready() {
  _ghprompt_receive $1
  zle && { zle .reset-prompt; zle -R }
}

# Shows GitHub data for branch $2 of the repository in workdir $1.
_ghprompt_update() {
  emulate -L zsh
  _ghprompt_repo_url $1
  _ghprompt_workdir=$1 _ghprompt_branch=$2 _ghprompt_repo=$REPLY
  _ghprompt_render $1 $2 "$_ghprompt_repo"
  _ghprompt_fetch $1 $2 "$_ghprompt_repo"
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

# A command that can change a pull request or a remote: fetch again.
_ghprompt_preexec() {
  emulate -L zsh -o extended_glob
  [[ $2 == (|*[\;\&\|[:space:]])(gh[[:space:]]##pr|git[[:space:]]##(push|remote))([[:space:]]*|) ]] \
    && ghprompt_refresh
  return 0
}

# Forgets the cached remotes and makes every fetch due: the next prompt
# fetches again.
ghprompt_refresh() {
  _ghprompt_repos=()
  _ghprompt_due=()
}

# Prints what the plugin knows about the current branch.
ghprompt_status() {
  emulate -L zsh
  local key="$_ghprompt_repo $_ghprompt_branch"
  print -r -- "workdir:    ${_ghprompt_workdir:-(not in a git branch)}"
  print -r -- "branch:     $_ghprompt_branch"
  print -r -- "repository: ${_ghprompt_repo:-(no web URL for the remote)}"
  print -r -- "gh:         ${commands[gh]:-(not found)}"
  print -r -- "record:     ${${_ghprompt_data[$key]-}//$'\t'/ | }"
  if (( ${+_ghprompt_due[$key]} )); then
    print -r -- "next fetch: in $(( _ghprompt_due[$key] - EPOCHSECONDS > 0 ? _ghprompt_due[$key] - EPOCHSECONDS : 0 ))s"
  fi
  if (( ${_ghprompt_errors[$key]:-0} )); then
    print -r -- "errors:     $_ghprompt_errors[$key], last: $_ghprompt_error[$key]"
  fi
}

add-zsh-hook precmd _ghprompt_precmd
add-zsh-hook preexec _ghprompt_preexec
