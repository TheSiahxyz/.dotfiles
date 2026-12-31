#!/bin/zsh

### --- Packages --- ###
# Value format: "<subcmd> [args...]"
# Most tools use `init` (zoxide/atuin/batman/...); some use `hook` (direnv),
# `activate` (mise), `env` (fnm), etc. — encode it per-package.
typeset -A packages
packages=(
    atuin "init --disable-up-arrow"
    batman "init --export-env"
    direnv "hook"
    zoxide "init --cmd cd --hook prompt"
    tmuxdbussync "init"
)

# Output depends on the running session, so it must not be cached
uncached_packages=(tmuxdbussync)

### --- Eval Function --- ###
# The init output only changes with the program or its arguments, so keep it in
# a cache file whose first line identifies both.
eval_packages() {
    zmodload -F zsh/stat b:zstat
    local package bin key cached output cache_file cache_dir="${XDG_CACHE_HOME:-${HOME}/.cache}/zsh/init"
    local -a parts cmd mtime
    for package in ${(k)packages}; do
        bin=${commands[$package]}
        parts=(${(s: :)packages[$package]})
        [[ -n $bin ]] && (( $#parts )) || continue
        cmd=("$package" "$parts[1]" zsh "${(@)parts[2,-1]}")

        cache_file="$cache_dir/$package.zsh"
        zstat -A mtime +mtime "$bin"
        key="# $bin $mtime $cmd"
        cached=
        [[ -r $cache_file ]] && IFS= read -r cached <"$cache_file"
        if (( ${uncached_packages[(Ie)$package]} )) || [[ $cached != "$key" ]]; then
            output="$("${cmd[@]}")" || continue
            if (( ! ${uncached_packages[(Ie)$package]} )); then
                mkdir -p "$cache_dir"
                print -r -- "$key"$'\n'"$output" >|"$cache_file"
            fi
            eval "$output"
        else
            source "$cache_file"
        fi
    done
}

### --- Init --- ###
eval_packages
