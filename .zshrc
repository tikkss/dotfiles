# Set up the prompt

autoload -Uz promptinit
promptinit
# Disable for starship
# prompt adam1

setopt histignorealldups sharehistory

# Use emacs keybindings even if our EDITOR is set to vi
bindkey -e

# Keep 10000 lines of history within the shell and save it to ~/.zsh_history:
HISTSIZE=10000
SAVEHIST=10000
HISTFILE=~/.zsh_history

# Use modern completion system
autoload -Uz compinit
compinit

zstyle ':completion:*' auto-description 'specify: %d'
zstyle ':completion:*' completer _expand _complete _correct _approximate
zstyle ':completion:*' format 'Completing %d'
zstyle ':completion:*' group-name ''
zstyle ':completion:*' menu select=2
# eval "$(dircolors -b)"
zstyle ':completion:*:default' list-colors ${(s.:.)LS_COLORS}
zstyle ':completion:*' list-colors ''
zstyle ':completion:*' list-prompt %SAt %p: Hit TAB for more, or the character to insert%s
zstyle ':completion:*' matcher-list '' 'm:{a-z}={A-Z}' 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=* l:|=*'
zstyle ':completion:*' menu select=long
zstyle ':completion:*' select-prompt %SScrolling active: current selection at %p%s
zstyle ':completion:*' use-compctl false
zstyle ':completion:*' verbose true

zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#)*=0=01;31'
zstyle ':completion:*:kill:*' command 'ps -u $USER -o pid,%cpu,tty,cputime,cmd'

# Basics
# ---

# bash like
bindkey \^U backward-kill-line

# Do not save to history if it starts with a space
setopt hist_ignore_space

alias g=git
# Keep the messages of git in English
alias git="LC_MESSAGES=C git"
alias ll="ls -al --color=auto"
alias ls="ls --color=auto"

[ -f ~/.zshrc.local ] && source ~/.zshrc.local
[ -f ~/.zshrc.work ] && source ~/.zshrc.work

export EDITOR=nvim

export CARGO_HOME="$HOME/.cargo"
export PATH="$CARGO_HOME/bin:$PATH"

type fzf > /dev/null 2>&1 && eval "$(fzf --zsh)"
[ -f ~/.fzf.zsh ] && source ~/.fzf.zsh
export FZF_DEFAULT_OPTS="--height 40% --reverse --border"

export GOPATH="$HOME"
export PATH="$GOPATH/bin:$PATH"

export NODENV_ROOT="$HOME/.nodenv"
export PATH="$NODENV_ROOT/bin:$PATH"

export RBENV_ROOT="$HOME/.rbenv"
export PATH="$RBENV_ROOT/bin:$PATH"
eval "$(rbenv init - zsh)"

export CARGO_ROOT="$HOME/.cargo"
export PATH="$CARGO_ROOT/bin:$PATH"

# Generated for envman. Do not edit.
[ -s "$HOME/.config/envman/load.sh" ] && source "$HOME/.config/envman/load.sh"

eval "$(starship init zsh)"

export PATH="$HOME/.local/bin:$PATH"
eval "$(zoxide init zsh)"

WORDCHARS=${WORDCHARS:s,/,,}

# Plugins
# ---

source ~/.zsh.d/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
source ~/.zsh.d/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# Functions
# ---

# Ctrl+z switches between the shell and the suspended job
function toggle-job() {
  if [[ -z "$BUFFER" ]]; then
    BUFFER=" fg"
    zle accept-line
  else
    zle push-input
  fi
}
zle -N toggle-job
bindkey "^z" toggle-job

function ghq-fzf() {
  local selected_repo=$(ghq list | fzf --query="$LBUFFER")

  if [ -n "$selected_repo" ]; then
    selected_repo=$(ghq list --full-path --exact $selected_repo)
    BUFFER="cd ${selected_repo}"
    zle accept-line
  fi

  zle reset-prompt
}
zle -N ghq-fzf
bindkey "^g" ghq-fzf

function git-branch-fzf() {
  local selected_branch=$(git branch --sort=-committerdate | fzf --query="$LBUFFER" | sed -e "s/^.* //g")
  
  if [ -n "$selected_branch" ]; then
    BUFFER="git switch ${selected_branch}"
    zle accept-line
  fi

  zle reset-prompt
}
zle -N git-branch-fzf
bindkey "^]" git-branch-fzf

function history-fzf() {
  local selected_history=$(history -nr -1000 | fzf --query="$LBUFFER")

  if [ -n "$selected_history" ]; then
    BUFFER="$selected_history"
    zle end-of-line
  fi

  zle redisplay
}
zle -N history-fzf
bindkey "^r" history-fzf

function ide() {
  if [[ -z "$TMUX" && -n "$REX_BLOCK" ]]; then
    # Rex for Windows opens PowerShell, so ask for zsh in WSL there
    local options="\"cwd\":\"$PWD\""
    if [[ -n "$WSL_DISTRO_NAME" ]]; then
      options="\"shell\":\"none\",\"command\":[\"wsl.exe\",\"--distribution\",\"$WSL_DISTRO_NAME\",\"--cd\",\"$PWD\",\"--exec\",\"zsh\",\"-l\"]"
    fi
    # \f is ctrl+l, which clears the screen
    local pane="{\"block\":{\"flavor\":\"com.superlogical.terminal.shell\",\"options\":{$options,\"initial_input\":\"\\f\"}}}"
    local panes="{\"split\":{\"direction\":\"horizontal\",\"ratio\":0.34,\"before\":$pane,\"after\":{\"split\":{\"direction\":\"horizontal\",\"before\":$pane,\"after\":$pane}}}}"

    # One call makes the three panes, because each rex.exe takes a while in WSL
    local made=$(rex api call -s "$REX_BLOCK" session.new_split \
      "{\"anchor_id\":\"$REX_BLOCK\",\"direction\":\"vertical\",\"side\":\"after\",\"ratio\":0.7,\"layout\":$panes}")
    clear

    # Autobalance Splits evens out the top and the bottom. Move the border
    # back after it has, or it evens them out again.
    if [[ "$made" =~ '"block_ids": *\[ *"([^"]+)"' ]]; then
      {
        sleep 0.5
        rex api call -s "$REX_BLOCK" session.resize_pane \
          "{\"direction\":\"vertical\",\"before_block_id\":\"$REX_BLOCK\",\"after_block_id\":\"$match[1]\",\"ratio\":0.7}" > /dev/null
      } &!
    fi
    return
  fi

  tmux split-window -v -l 30%
  tmux split-window -h -l 66%
  tmux split-window -h -l 50%

  tmux send-keys C-l
  tmux select-pane -L
  tmux send-keys C-l
  tmux select-pane -L
  tmux send-keys C-l
  tmux select-pane -U
  tmux send-keys C-l
}

# Ctrl+j opens nvim at the first change. In nvim, Ctrl+j goes on to the next change
function read-changes() {
  if [[ -z "$BUFFER" ]]; then
    BUFFER=" nvim -c 'execute \"normal \\<C-j>\"'"
  fi
  zle accept-line # With a command typed, Ctrl+j runs it as before
}
zle -N read-changes
bindkey "^j" read-changes

