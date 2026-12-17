#!/bin/sh
# Store the current and previous workspace, and the current and previous tab of each workspace.
PATH=/opt/homebrew/bin:/usr/local/bin:$PATH # herdr may start without the Homebrew path
set -- $(printf '%s' "$HERDR_PLUGIN_EVENT_JSON" | jq -r '.data | .workspace_id, .tab_id')
[ -n "$2" ] || exit 0
dir="${XDG_RUNTIME_DIR:-$HOME/.cache}/herdr-last/$(printf '%s' "$HERDR_SOCKET_PATH" | cksum | cut -d' ' -f1)"
mkdir -p "$dir"
# macOS has no flock; give up waiting after a second in case a lock was left behind
n=0
until mkdir "$dir/lock.d" 2>/dev/null || [ $((n += 1)) -gt 20 ]; do sleep 0.05; done
trap 'rmdir "$dir/lock.d" 2>/dev/null' EXIT
remember() { # name, new id
  old=$(cat "$dir/$1.cur" 2>/dev/null)
  [ "$old" = "$2" ] && return
  [ -n "$old" ] && printf '%s\n' "$old" >"$dir/$1.prev"
  printf '%s\n' "$2" >"$dir/$1.cur"
}
remember workspace "$1"
remember "tab-$1" "$2"
