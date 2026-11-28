# Powerlevel10k: the `ghprompt` segment, and the issue link in the branch of
# the `vcs` segment when the config formats it with my_git_formatter.

# Called while the prompt expands: VCS_STATUS_* hold the git status of now.
_ghprompt_p10k_sync() {
  (( ${+VCS_STATUS_RESULT} )) || return 0
  if [[ $VCS_STATUS_RESULT == ok-* && -n $VCS_STATUS_LOCAL_BRANCH && -n $VCS_STATUS_WORKDIR ]]; then
    _ghprompt_update $VCS_STATUS_WORKDIR $VCS_STATUS_LOCAL_BRANCH
  else
    _ghprompt_clear
  fi
  return 0
}
functions -M _ghprompt_p10k_sync 0 0

# Defined at load time: p10k may render the first prompt before the setup.
prompt_ghprompt() {
  p10k segment -c '${$((_ghprompt_p10k_sync()))+$GHPROMPT_INFO}' -e -t '$GHPROMPT_INFO'
}

_ghprompt_p10k_setup() {
  (( $+functions[p10k] )) || return 0

  # With the vcs segment, gitstatus gives the branch: no git call in precmd.
  if (( ${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[(I)vcs]:-0} + ${POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS[(I)vcs]:-0} )); then
    _ghprompt_external=1
  fi

  (( $+functions[my_git_formatter] && ! $+functions[_ghprompt_p10k_git_formatter] )) || return 0
  functions[_ghprompt_p10k_git_formatter]=$functions[my_git_formatter]
  my_git_formatter() {
    _ghprompt_p10k_git_formatter "$@"
    local -i ret=$?
    emulate -L zsh
    # P9K_CONTENT is set while gitstatus is loading: no branch to link yet.
    if [[ -z $P9K_CONTENT ]]; then
      _ghprompt_p10k_sync
      (( $#_ghprompt_ctx )) && my_git_format=${my_git_format/${(b)_ghprompt_ctx[1]}/$_ghprompt_ctx[2]}
    fi
    return ret
  }
}
