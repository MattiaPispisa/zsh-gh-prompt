# Oh My Zsh themes: the issue link in the branch that git_prompt_info prints.

_ghprompt_omz_setup() {
  (( $+functions[git_prompt_info] && ! $+functions[_ghprompt_omz_git_prompt_info] )) || return 0
  functions[_ghprompt_omz_git_prompt_info]=$functions[git_prompt_info]
  git_prompt_info() {
    local out
    out=$(_ghprompt_omz_git_prompt_info "$@")
    (( $#_ghprompt_ctx )) && out=${out/${(b)_ghprompt_ctx[1]}/$_ghprompt_ctx[2]}
    print -rn -- $out
  }
}
