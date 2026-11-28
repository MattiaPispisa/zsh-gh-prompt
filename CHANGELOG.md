# Changelog

## Unreleased

- Issue link in the branch name, with a configurable pattern and URL.
- Pull request of the branch, fetched in the background with `gh` and
  cached with a ttl; errors keep the last answer and retry.
- Linked issues: the ones the pull request closes and the ones linked with
  `ghprompt_issue`.
- Private GitHub servers (hosts map) and forks (remote style).
- Integrations: Powerlevel10k, Oh My Zsh themes, `vcs_info`, plain prompts.
- `ghprompt_refresh` and `ghprompt_status` commands.
