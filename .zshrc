export PATH=$HOME/neovim/bin:$HOME/bin:/usr/local/bin:/opt/homebrew/bin:$PATH

export PATH="$HOME/.local/bin:$PATH"

# Path to your oh-my-zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set name of the theme to load --- if set to "random", it will
# load a random theme each time oh-my-zsh is loaded, in which case,
# to know which specific one was loaded, run: echo $RANDOM_THEME
# See https://github.com/ohmyzsh/ohmyzsh/wiki/Themes
ZSH_THEME="lambda"

# Set list of themes to pick from when loading at random
# Setting this variable when ZSH_THEME=random will cause zsh to load
# a theme from this variable instead of looking in $ZSH/themes/
# If set to an empty array, this variable will have no effect.
# ZSH_THEME_RANDOM_CANDIDATES=( "robbyrussell" "agnoster" )

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
# zstyle ':omz:update' mode auto      # update automatically without asking
zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
# zstyle ':omz:update' frequency 13

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# disable OMZ's auto-title; we set our own below (git-repo-aware)
DISABLE_AUTO_TITLE="true"

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# e.g. COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
# HIST_STAMPS="mm/dd/yyyy"

# Would you like to use another custom folder than $ZSH/custom?
# ZSH_CUSTOM=/path/to/new-custom-folder

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(
  1password
  docker
  gh
  vi-mode
  z
)

source $ZSH/oh-my-zsh.sh

# User configuration

export EDITOR='nvim'

# Set personal aliases, overriding those provided by oh-my-zsh libs,
# plugins, and themes. Aliases can be placed here, though oh-my-zsh
# users are encouraged to define aliases within the ZSH_CUSTOM folder.
# For a full list of active aliases, run `alias`.
# Load the dry-run-first branch housekeeper from this dotfiles checkout.
gitclean_script="${${(%):-%N}:A:h}/gitclean.zsh"
if [ -f "$gitclean_script" ]; then
  source "$gitclean_script"
fi
unset gitclean_script
source "${${(%):-%N}:A:h}/ghostty-themes.zsh"
alias gpu='git push -u origin HEAD'
alias gpun='git push --no-verify -u origin HEAD'
alias gpf='git push --force-with-lease origin HEAD'
alias gpfn='git push --no-verify --force-with-lease origin HEAD'
alias gca='git commit --amend --no-edit'
alias gcn='git commit --no-verify'
alias gcan='git commit --no-verify --amend --no-edit'
# show the diff that will appear in a PR
alias gdpr='git diff origin/main...HEAD'
# https://piechowski.io/post/git-commands-before-reading-code/
alias gchg='git log --format=format: --name-only --since="1 year ago" | sort | uniq -c | grep -vE "pnpm-lock.yaml|package.json" | sort -nr | head -20'
alias gwho='git shortlog -sn --no-merges'
alias gbugs='git log -i -E --grep="fix|bug|broken" --name-only --format="" | sort | uniq -c | grep -vE "pnpm-lock.yaml|yarn.lock|package.json" | sort -nr | head -20'
alias gspeed='git log --format="%ad" --date=format:"%Y-%m" | sort | uniq -c'
alias gfire='git log --oneline --since="1 year ago" | grep -iE "revert|hotfix|emergency|rollback"'

alias ll="ls -alh"
alias ls="ls -G" # colors in ls

# grep processes but keep header row
alias psaux="ps aux | head -1; ps aux | grep"

# make sure to use keychain for ssh key passphrase
ssh-add -K ~/.ssh/id_ed25519 &> /dev/null
ssh-add -A &> /dev/null

# initialise completions with ZSH's compinit
autoload -Uz compinit && compinit


export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion

# automatically use .nvmrc file to control node version if entering a directory that has one
# place this after nvm initialization!
autoload -U add-zsh-hook

load-nvmrc() {
  local nvmrc_path
  nvmrc_path="$(nvm_find_nvmrc)"

  if [ -n "$nvmrc_path" ]; then
    local nvmrc_node_version
    nvmrc_node_version=$(nvm version "$(cat "${nvmrc_path}")")

    if [ "$nvmrc_node_version" = "N/A" ]; then
      nvm install
    elif [ "$nvmrc_node_version" != "$(nvm version)" ]; then
      nvm use
    fi
  elif [ -n "$(PWD=$OLDPWD nvm_find_nvmrc)" ] && [ "$(nvm version)" != "$(nvm version default)" ]; then
    echo "Reverting to nvm default version"
    nvm use default
  fi
}

add-zsh-hook chpwd load-nvmrc
load-nvmrc

# larger open files limit, its 2026
ulimit -n 8192

# load .env files
eval "$(direnv hook zsh)"

. "$HOME/.atuin/bin/env"

# load autin for fancier history
eval "$(atuin init zsh)"

# tab title: git repo name + branch when in a repo, else cwd basename.
# override per-tab from ghostty with ctrl+a , (prompt_tab_title).
set_tab_title() {
  local repo branch title
  repo=$(git rev-parse --show-toplevel 2>/dev/null)
  if [[ -n $repo ]]; then
    branch=$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)
    title="${repo:t}${branch:+ · $branch}"
  else
    title="${PWD:t}"
    [[ $PWD == $HOME ]] && title="~"
    [[ $PWD == "/" ]] && title="/"
  fi
  # OSC 0 sets both icon (tab) and window title
  printf '\e]0;%s\a' "$title"
}
add-zsh-hook precmd set_tab_title
add-zsh-hook chpwd set_tab_title

# remind me when i type full commands that have aliases
alias_reminder_script="${${(%):-%N}:A:h}/alias_reminder.zsh"
if [ -f "$alias_reminder_script" ]; then
  source "$alias_reminder_script"
fi
unset alias_reminder_script

# directory-aware claude account switching (work vs personal)
claude_account_script="${${(%):-%N}:A:h}/ai/claude_account.zsh"
if [ -f "$claude_account_script" ]; then
  source "$claude_account_script"
fi
unset claude_account_script

# directory-aware Codex account switching (work vs personal)
codex_account_script="${${(%):-%N}:A:h}/ai/codex_account.zsh"
if [ -f "$codex_account_script" ]; then
  source "$codex_account_script"
fi
unset codex_account_script

#Optionally source local stuff for creds and other things that don't go in source control
if [ -f ~/.zshrc.local ]; then
  source ~/.zshrc.local
fi


# PostgreSQL tools for Droplet local development
export PATH="/opt/homebrew/opt/libpq/bin:$PATH"

# pnpm
# Append, not prepend, so nvm's corepack pnpm shim wins and the global pnpm is only a fallback.
export PNPM_HOME='/Users/jamison/Library/pnpm'
case ":$PATH:" in
  *":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PATH:$PNPM_HOME/bin" ;;
esac
# pnpm end

# opencode
export PATH=/Users/jamison/.opencode/bin:$PATH
