#!/bin/sh
# Store the current and previous workspace, and the current and previous tab of each workspace.
set -- $(printf '%s' "$HERDR_PLUGIN_EVENT_JSON" | jq -r '.data | .workspace_id, .tab_id')
[ -n "$2" ] || exit 0
dir="${XDG_RUNTIME_DIR:-$HOME/.cache}/herdr-last/$(printf '%s' "$HERDR_SOCKET_PATH" | cksum | cut -d' ' -f1)"
mkdir -p "$dir"
exec 9>"$dir/lock"
flock 9
remember() { # name, new id
  old=$(cat "$dir/$1.cur" 2>/dev/null)
  [ "$old" = "$2" ] && return
  [ -n "$old" ] && printf '%s\n' "$old" >"$dir/$1.prev"
  printf '%s\n' "$2" >"$dir/$1.cur"
}
remember workspace "$1"
remember "tab-$1" "$2"
