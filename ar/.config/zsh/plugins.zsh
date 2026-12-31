#!/bin/zsh

[[ "$XDG_SCRIPTS_HOME" == "$HOME/.local/bin" ]] || return
[[ "$ZDOTDIR" == "$HOME/.config/zsh" ]] || return
[[ "$ZPLUGINDIR" == "$XDG_DATA_HOME/zsh" ]] || return

### --- Plugins --- ###
plugins=(
    "Aloxaf/fzf-tab"
    # "jeffreytse/zsh-vi-mode"
    "kutsan/zsh-system-clipboard"
    # "MichaelAquilina/zsh-you-should-use"
    # "marlonrichert/zsh-autocomplete"
    "ohmyzsh/command-not-found"
    #"ohmyzsh/sudo"
    # "romkatv/powerlevel10k"
    "wfxr/forgit"
    "zdharma-continuum/fast-syntax-highlighting"
    "zsh-users/zsh-autosuggestions"
    "zsh-users/zsh-completions"
)

### --- Source Plugins --- ###
# Check plugins
zsh_check_plugins() {
    local plugin missing=
    for plugin in "${plugins[@]}"; do
        [ -d "$ZPLUGINDIR/${plugin:t}" ] || missing=1
    done
    if [ -n "$missing" ]; then
        zsh_add_plugins "${plugins[@]}"
    else
        for plugin in "${plugins[@]}"; do
            zsh_source_plugin "${plugin:t}/${plugin:t}"
        done
    fi
}

# Function to source plugin files
zsh_source_plugin() {
    local file ext
    for file in "$@"; do
        for ext in plugin.zsh zsh zsh-theme; do
            [ -f "$ZPLUGINDIR/$file.$ext" ] && { . "$ZPLUGINDIR/$file.$ext"; break; }
        done
    done
}

# Function to add plugins
zsh_add_plugins() {
    for plugin do
        PLUGIN_NAME="${plugin:t}"
        PLUGIN_PATH="$ZPLUGINDIR/$PLUGIN_NAME"

        if [ -d "$PLUGIN_PATH" ]; then
            zsh_source_plugin "$PLUGIN_NAME/$PLUGIN_NAME"
        else
            ORG_NAME="${plugin:h}"
            case "$ORG_NAME" in
                "ohmyzsh")
                    [ ! -d "$ZPLUGINDIR/oh-my-zsh" ] && git clone --depth=1 https://github.com/ohmyzsh/ohmyzsh.git "$ZPLUGINDIR/oh-my-zsh" >/dev/null 2>&1

                    OHMYZSH_PLUGIN_PATH="$ZPLUGINDIR/oh-my-zsh/plugins/$PLUGIN_NAME"
                    cp -r "$OHMYZSH_PLUGIN_PATH" "$ZPLUGINDIR/" >/dev/null 2>&1
                    rm -rf "$ZPLUGINDIR/oh-my-zsh" >/dev/null 2>&1
                    ;;
                *)
                    git clone "https://github.com/$plugin.git" "$PLUGIN_PATH" >/dev/null 2>&1
                    ;;
            esac
            rm -rf "$PLUGIN_PATH/.git"
            chmod +x "$PLUGIN_PATH"
        fi
    done
}

# Function to sync plugins
zsh_sync_plugins() {
    ACTIVE_PLUGINS=("${plugins[@]:t}")

    for PLUGIN_DIR in "$ZPLUGINDIR"/*; do
        if [ -d "$PLUGIN_DIR" ]; then
            PLUGIN_NAME="${PLUGIN_DIR:t}"

            (( ${ACTIVE_PLUGINS[(Ie)$PLUGIN_NAME]} )) || {
                echo "Removing unused plugin: $PLUGIN_NAME"
                rm -rf "$PLUGIN_DIR"
            }
        fi
    done
}

# Function to update plugins
# Since .git folder in each plugin dir is removed,
# Delete all plugins and install them agian
# .git is searched in Neovim projects
alias zup=zsh_update_plugins
zsh_update_plugins() {
    [ -d "$ZPLUGINDIR" ] && rm -rf "$ZPLUGINDIR" && zsh_check_plugins "${plugins[@]}"
    zsh_sync_plugins
}

zsh_check_plugins "${plugins[@]}"
zsh_sync_plugins
