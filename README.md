# zsh-gh-prompt

GitHub in your zsh prompt:

- **Issue link in the branch.** The issue number in the branch name
  (`issues/234`, `feat/12-login`, `99-fix`) becomes a link to the issue.
- **Pull request of the branch.** Its number links to it, and its state is
  shown in color: `#238 open`, `#235 merged`.
- **Linked issues.** The issues that the pull request closes, and the issues
  you link by hand, show next to it: `#238 open → #233`.

The links are [OSC 8 hyperlinks](https://gist.github.com/egmontkob/eb114294efbcd5adb1944c9f3cb5feda):
Cmd+click (macOS) or Ctrl+click opens them in terminals that support them,
such as Ghostty, iTerm2, WezTerm and kitty.

It works with a plain `PROMPT`, Powerlevel10k, Oh My Zsh themes and
`vcs_info`. It also works with GitHub Enterprise and other private servers.

## How it works

- The issue link is local: a regular expression on the branch name. No
  network call.
- The pull request comes from `gh pr list --head <branch>`. It runs in the
  background, so the prompt never waits. When the answer arrives, the prompt
  is drawn again.
- Answers are cached per repository and branch, for 60 seconds by default.
  An error keeps the last answer and retries a few seconds later.
- `gh pr …`, `git push` and `git remote …` make the next prompt fetch again.

## Requirements

- zsh. The tests run on zsh 5.9.
- [`gh`](https://cli.github.com), logged in (`gh auth login`), for the pull
  request and the issues it closes. Without `gh` you still get the issue link
  in the branch and the issues you link by hand.
- A terminal with OSC 8 hyperlinks. Without them, turn the links off (see
  [Configuration](#configuration)).

## Install

**Oh My Zsh**

```zsh
git clone https://github.com/MattiaPispisa/zsh-gh-prompt \
  ${ZSH_CUSTOM:-~/.oh-my-zsh/custom}/plugins/zsh-gh-prompt
```

Then add it to the plugins in `~/.zshrc`: `plugins=(... zsh-gh-prompt)`.

**zinit**: `zinit light MattiaPispisa/zsh-gh-prompt`

**antidote**: add `MattiaPispisa/zsh-gh-prompt` to `~/.zsh_plugins.txt`.

**By hand**: clone the repository and add to `~/.zshrc`:

```zsh
source /path/to/zsh-gh-prompt/zsh-gh-prompt.plugin.zsh
```

## Show it in your prompt

### Powerlevel10k

The issue link in the branch is automatic when your `~/.p10k.zsh` formats
Git with `my_git_formatter` (the default of `p10k configure`).

For the pull request, add the `ghprompt` segment to a prompt in
`~/.p10k.zsh`:

```zsh
typeset -g POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(
  ...
  ghprompt
)
```

### Oh My Zsh themes

The issue link in the branch is automatic in themes that use
`git_prompt_info`, like the default `robbyrussell`. For the pull request,
add this after `source $ZSH/oh-my-zsh.sh`:

```zsh
RPROMPT='${GHPROMPT_INFO}'
```

### Your own prompt

The plugin fills these parameters before each prompt. Put them in `PROMPT`
or `RPROMPT` with single quotes, and turn on `prompt_subst`:

```zsh
setopt prompt_subst
PROMPT='%~ ${GHPROMPT_BRANCH} %# '
RPROMPT='${GHPROMPT_INFO}'
```

| Parameter | Content |
| --- | --- |
| `GHPROMPT_BRANCH` | the branch name, with the issue number linked |
| `GHPROMPT_PR` | the pull request: `#238 open` |
| `GHPROMPT_ISSUES` | the linked issues: `→ #233` |
| `GHPROMPT_INFO` | `GHPROMPT_PR` and `GHPROMPT_ISSUES` together |
| `GHPROMPT_PR_NUMBER`, `GHPROMPT_PR_STATE`, `GHPROMPT_PR_URL` | the raw values, without colors or links |

The first four are prompt strings: they hold `%F{…}` colors and the links.

With `vcs_info`, the issue link in `%b` is automatic.

## Commands

| Command | What it does |
| --- | --- |
| `ghprompt_issue 12 [ABC-3 ...]` | Links issues to the current branch. They are stored in the git config of the repository (`branch.<name>.ghprompt-issue`). No argument prints them, `-d` removes them. |
| `ghprompt_refresh` | Forgets the cache: the next prompt fetches again. Use it after you change a `zstyle`. |
| `ghprompt_status` | Prints what the plugin knows about the current branch, and the last error. |

## Configuration

Settings are `zstyle`s. Put them in `~/.zshrc`. The context is
`:ghprompt:<feature>:<repository folder>`, so a setting can apply to every
repository (`*`) or only to some:

```zsh
zstyle ':ghprompt:pr:*' ttl 120
zstyle ':ghprompt:repo:*/work/*' remote upstream
```

| Context | Style | Default | Meaning |
| --- | --- | --- | --- |
| `:ghprompt:issue-link:*` | `enabled` | `yes` | link the issue number in the branch |
| | `pattern` | `(^\|[/_#-])([0-9]+)([/_-]\|$)` | regular expression that finds the issue in the branch name |
| | `group` | `2` | the capture group of `pattern` that holds the issue |
| | `url` | `%r/issues/%n` | issue URL: `%r` is the repository URL, `%n` the issue |
| `:ghprompt:pr:*` | `enabled` | `yes` | show the pull request |
| | `ttl` | `60` | seconds before a pull request is fetched again |
| | `miss-ttl` | the `ttl` | seconds before a branch without a pull request is fetched again |
| | `timeout` | `30` | seconds before a fetch is given up |
| | `format` | `%F{%c}%p %s%f` | `%p` linked `#number`, `%n` number, `%s` state, `%c` color, `%u` URL |
| | `colors` | `open 76 draft 244 merged 141 closed 196` | color of each state; set only the ones you want to change |
| | `states` | the state name | label of each state, for example `merged ✔` |
| `:ghprompt:issues:*` | `enabled` | `yes` | show the linked issues |
| | `max` | `1` | issues to show; the rest becomes `+N`. `0` shows all |
| | `format` | `→ %i` | `%i` is the list of linked issues |
| `:ghprompt:hyperlinks:*` | `enabled` | `yes` | write OSC 8 links; `no` leaves the text only |
| `:ghprompt:repo:*` | `remote` | `origin` | the remote that names the repository |
| | `hosts` | | pairs of `host` `web URL`, see below |
| `:ghprompt:setup` | `integrations` | `p10k omz vcs_info` | the integrations to set up |

Examples:

```zsh
# Symbols instead of words.
zstyle ':ghprompt:pr:*' states open '●' draft '○' merged '✔' closed '✘'

# Jira keys in the branch name: feat/ABC-42-login.
zstyle ':ghprompt:issue-link:*' pattern '(^|/)([A-Z]+-[0-9]+)'
zstyle ':ghprompt:issue-link:*' url 'https://jira.example.com/browse/%n'
```

### Private GitHub servers

The plugin builds the web URL from the remote: `git@host:owner/repo` becomes
`https://host/owner/repo`. When the remote host is not the web host (an ssh
alias, another port, another name), map it with `hosts`:

```zsh
zstyle ':ghprompt:repo:*' hosts \
  github-work            https://github.com \
  git.example.com:2222   https://github.example.com
```

A key with a port matches first, then the host alone. Log `gh` in to the
server too: `gh auth login --hostname github.example.com`.

### Forks

On a fork, the pull requests and issues live in the parent repository. Name
its remote:

```zsh
zstyle ':ghprompt:repo:*/my-fork' remote upstream
```

## Development

```zsh
zsh tests/run.zsh
```

Each test file runs in a clean `zsh -f`. A fake `gh` in `PATH` answers for
GitHub. `tests/test_async.zsh` starts an interactive zsh in a pseudo-terminal
to test the background fetch.

## License

MIT
