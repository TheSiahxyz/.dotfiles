#!/bin/zsh

### --- Prompt --- ###
(( $+functions[colors] )) && unfunction colors  # scripts.zsh has its own `colors`; do not run it on re-source
autoload -U colors && colors
autoload -Uz add-zsh-hook vcs_info
setopt prompt_subst
add-zsh-hook precmd vcs_info
PROMPT='%B%{$fg[red]%}[%{$fg[yellow]%}%n%{$fg[green]%}@%{$fg[blue]%}%M %{$fg[magenta]%}%~%{$fg[red]%}]%F{green}${vcs_info_msg_0_}%{$reset_color%}$%b '
zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:*' check-for-changes false  # +vi-git-status sets %u and %c itself
zstyle ':vcs_info:git:*' formats       "%{$fg[blue]%}(%{$fg[white]%}%b%{$fg[blue]%}:%r%{$fg[yellow]%}%u%m%{$fg[magenta]%}%c%{$fg[blue]%})"
zstyle ':vcs_info:git:*' actionformats "%{$fg[blue]%}(%{$fg[white]%}%b%{$fg[blue]%}:%r%{$reset_color%}|%{$fg[red]%}%a%u%c%{$fg[blue]%})"
zstyle ':vcs_info:git*+set-message:*' hooks git-status
# Read every marker from a single `git status` call to keep the prompt fast:
# * unstaged, + staged, % untracked, < behind, > ahead (<> diverged)
+vi-git-status() {
    local line unstaged staged untracked
    local -i ahead=0 behind=0
    for line in ${(f)"$(git status --porcelain=v2 --branch --no-renames --ignore-submodules=dirty 2>/dev/null)"}; do
        case $line in
            '# branch.ab '*) ahead=${${line#*+}%% *} behind=${line##*-} ;;
            [12u]' '*)
                [[ $line[3] != . ]] && staged='+'
                [[ $line[4] != . ]] && unstaged='*'
                ;;
            '? '*) untracked=1; break ;;    # untracked files are listed last
        esac
    done
    hook_com[unstaged]=$unstaged
    hook_com[staged]=$staged
    [[ -n $untracked ]] && hook_com[misc]+="%{$fg[yellow]%}%%"
    (( behind )) && hook_com[misc]+="%{$fg[red]%}<"
    (( ahead )) && hook_com[misc]+="%{$fg[green]%}>"
    return 0
}

### --- ZSH --- ###
# GnuPG
unset SSH_AGENT_PID
[[ $SSH_AUTH_SOCK == */S.gpg-agent.ssh ]] || export SSH_AUTH_SOCK="$(gpgconf --list-dirs agent-ssh-socket)"
export GPG_TTY=$TTY
gpg-connect-agent updatestartuptty /bye &>/dev/null &!   # also starts the agent

# Options
stty -ixon  # Disable Ctrl+S and Ctrl+Q flow control
setopt autocd
setopt extendedglob
setopt nomatch
setopt menucomplete
setopt interactive_comments
unsetopt bad_pattern

# History in cache directory
HISTSIZE=10000000
SAVEHIST=10000000
HISTFILE="${XDG_DATA_HOME:-${HOME}/.local/share}/history/sh_history"
setopt share_history    # also appends each command immediately
setopt hist_ignore_all_dups
setopt hist_ignore_space    # ignores all commands starting with a blank space! Usefull for passwords

# Style
ZSH_AUTOSUGGEST_PARTIAL_ACCEPT_WIDGETS+=(vi-forward-char forward-char)
ZSH_AUTOSUGGEST_ACCEPT_WIDGETS=(${ZSH_AUTOSUGGEST_ACCEPT_WIDGETS:#(vi-forward-char|forward-char)})
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=60'


### --- Autoload compinit and run it --- ###
typeset -U fpath
[ -d "$ZPLUGINDIR/zsh-completions/src" ] && fpath+=("$ZPLUGINDIR/zsh-completions/src")  # must precede compinit
autoload -Uz compinit       # Autoload compinit
_comp_options+=(globdots)   # Include hidden files in completion
compinit                    # Initialize completion system
zmodload zsh/complist       # Load completion list module
zmodload -i zsh/parameter   # Load last command output

# _dotbare_completion_cmd
zstyle ':completion:*' menu select  # selectable menu
zstyle ':completion:*' matcher-list 'm:{[:lower:][:upper:]-_}={[:upper:][:lower:]_-}' 'r:|=*' 'l:|=* r:|=*'     # case insensitive completion
zstyle ':completion:*' special-dirs true    # Complete . and .. special directories
zstyle ':completion:*:*:kill:*:processes' list-colors '=(#b) #([0-9]#) ([0-9a-z-]#)*=01;34=0=01'    # colorize kill list

# fzf-tab
zstyle ':completion:*:git-checkout:*' sort false    # disable sort when completing `git checkout`
zstyle ':completion:*:descriptions' format '[%d]'   # set descriptions format to enable group support
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}   # set list-colors to enable filename colorizing
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always $realpath'   # preview directory's content with eza when completing cd
zstyle ':fzf-tab:*' switch-group ',' '.'    # switch group using `,` and `.`


### --- Load ZSH Configs, Aliases, Functions, and Shortcuts --- ###
# NOTE: the sequence of sourcing files is strict. Be careful to change the sequence.
zshrc_files=("${ZDOTDIR:-${HOME}/.config/zsh}"/{git,autocomplete,scripts,keymaps,plugins,packages}.zsh)
# p10k.zsh only configures the powerlevel10k theme
[ -d "$ZPLUGINDIR/powerlevel10k" ] && zshrc_files=("${ZDOTDIR:-${HOME}/.config/zsh}/p10k.zsh" $zshrc_files)
zshrc_files+=("${XDG_CONFIG_HOME:-${HOME}/.config}"/shell/{aliasrc,git-aliasrc,shortcutrc,shortcutenvrc,zshnameddirrc})
for zshrc_file in $zshrc_files; do
    [ -f "$zshrc_file" ] && source "$zshrc_file"
done
unset zshrc_file zshrc_files


### --- SECRETS --- ###
export_pass() {
    local var="$1" entry="$2" value
    value="$(pass show "$entry" 2>/dev/null | head -n1)"
    [ -n "$value" ] && export "$var=$value"
    return 0
}

if command -v pass >/dev/null 2>&1 && [ -d "${PASSWORD_STORE_DIR:-${HOME}/.password-store}" ]; then
    ### --- AVANTE --- ###
    export_pass AVANTE_ANTHROPIC_API_KEY api/claude/nvim
    export_pass AVANTE_OPENAI_API_KEY api/chatGPT/nvim
    # export_pass AVANTE_AZURE_OPENAI_API_KEY api/azure/nvim
    # export_pass AVANTE_GEMINI_API_KEY api/gemini/nvim
    # export_pass AVANTE_CO_API_KEY api/cohere/nvim
    # export_pass AVANTE_AIHUBMIX_API_KEY api/aihubmix/nvim
    # export_pass AVANTE_MOONSHOT_API_KEY api/moonshot/nvim

    ### --- OPENAI --- ###
    # same entry as AVANTE_OPENAI_API_KEY: do not decrypt it twice
    [ -n "$AVANTE_OPENAI_API_KEY" ] && export OPENAI_API_KEY="$AVANTE_OPENAI_API_KEY"
fi

### --- ASDF --- ###
# Fixed path instead of `brew --prefix asdf`, which starts brew twice per shell.
[ -f /opt/homebrew/opt/asdf/libexec/asdf.sh ] && . /opt/homebrew/opt/asdf/libexec/asdf.sh
