# vcs_info: the issue link in %b, through a set-message hook.

+vi-ghprompt() {
  [[ -n ${hook_com[base]} && -n ${hook_com[branch_orig]} ]] || return 0
  _ghprompt_repo_url ${hook_com[base]}
  _ghprompt_branch_link ${hook_com[base]} ${hook_com[branch_orig]} "$REPLY"
  (( $#_ghprompt_ctx )) && hook_com[branch]=${hook_com[branch]/${(b)_ghprompt_ctx[3]}/$_ghprompt_ctx[2]}
  return 0
}

# Adds the hook after the user's hooks.
_ghprompt_vcs_info_setup() {
  local -a hooks
  zstyle -g hooks ':vcs_info:git+set-message:*' hooks
  (( ${hooks[(Ie)ghprompt]} )) || zstyle ':vcs_info:git+set-message:*' hooks $hooks ghprompt
}
