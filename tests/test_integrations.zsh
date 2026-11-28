#!/usr/bin/env zsh
source ${0:A:h}/test-helper.zsh

typeset -g R=https://github.com/o/r T=$'\t'
make_repo $TMP/repo feat/12-x git@github.com:o/r.git
typeset -g LINKED="feat/$(link $R/issues/12 12)-x"

# --- setup ------------------------------------------------------------------

assert_equal 1 ${precmd_functions[(Ie)_ghprompt_setup]} "setup runs before the first prompt"
assert_equal 1 $+functions[prompt_ghprompt] "the p10k segment exists before the first prompt"
zstyle ':ghprompt:setup' integrations none
_ghprompt_setup
assert_equal 0 ${precmd_functions[(Ie)_ghprompt_setup]} "setup runs once"
zstyle -d ':ghprompt:setup'

# --- Powerlevel10k ----------------------------------------------------------

# Stand-ins for p10k and the formatter of ~/.p10k.zsh.
p10k() { print -r -- "${(q)@}" >> $TMP/p10k.log }
my_git_formatter() {
  emulate -L zsh
  typeset -g my_git_format="%76F${VCS_STATUS_LOCAL_BRANCH//\%/%%} !1"
}
typeset -ga POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(dir vcs)
_ghprompt_p10k_setup
assert_equal 1 $_ghprompt_external "vcs segment: no git call in precmd"

typeset -g VCS_STATUS_RESULT=ok-sync VCS_STATUS_WORKDIR=$TMP/repo VCS_STATUS_LOCAL_BRANCH=feat/12-x
my_git_formatter 1
assert_equal "%76F$LINKED !1" "$my_git_format" "p10k: issue linked in the vcs segment"
P9K_CONTENT=loading my_git_formatter 0
assert_equal "%76Ffeat/12-x !1" "$my_git_format" "p10k: nothing linked while loading"

prompt_ghprompt
local -a args=("${(@Q)${(z)$(<$TMP/p10k.log)}}")
assert_equal segment "$args[1]" "p10k: the segment"
_ghprompt_cache_put "$R feat/12-x" "ok${T}3${T}OPEN${T}$R/pull/3${T}${T}" 0
VCS_STATUS_LOCAL_BRANCH=feat/12-x
assert_equal "%F{76}$(link $R/pull/3 '#3') open%f" "${(e)args[3]}" "p10k: condition shows the info"
VCS_STATUS_RESULT=norepo-sync
assert_equal '' "${(e)args[3]}" "p10k: condition hides the segment outside a repository"

unset VCS_STATUS_RESULT
_ghprompt_update $TMP/repo feat/12-x
_ghprompt_p10k_sync
assert_equal "$LINKED" "$GHPROMPT_BRANCH" "p10k without gitstatus: the precmd state stays"

# --- Oh My Zsh --------------------------------------------------------------

git_prompt_info() { print -rn -- "git:(${$(command git branch --show-current)//\%/%%}) " }
_ghprompt_omz_setup
cd $TMP/repo
_ghprompt_update $TMP/repo feat/12-x
assert_equal "git:($LINKED) " "$(git_prompt_info)" "omz: issue linked in git_prompt_info"
_ghprompt_omz_setup
assert_equal "git:($LINKED) " "$(git_prompt_info)" "omz: wrapped once"

# --- vcs_info ---------------------------------------------------------------

autoload -Uz vcs_info
zstyle ':vcs_info:git+set-message:*' hooks mine
+vi-mine() { hook_com[branch]+=! }
zstyle ':vcs_info:*' formats '%b'
_ghprompt_vcs_info_setup
_ghprompt_vcs_info_setup
local -a hooks
zstyle -g hooks ':vcs_info:git+set-message:*' hooks
assert_equal 'mine ghprompt' "$hooks" "vcs_info: hook added once, after the user's"
_ghprompt_clear
vcs_info
assert_equal "$LINKED!" "$vcs_info_msg_0_" "vcs_info: issue linked in %b"

finish
