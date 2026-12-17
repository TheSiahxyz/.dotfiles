#!/bin/sh
# Keep <state>/herdr-root/<socket id>/<workspace id>, like tmux's session_path.
# A workspace's own cwd in herdr follows cd, so it cannot be read later.
PATH=/opt/homebrew/bin:/usr/local/bin:$PATH # herdr may start without the Homebrew path
id=$(printf '%s' "$HERDR_PLUGIN_EVENT_JSON" | jq -r '.data | .workspace_id // .workspace.workspace_id // empty')
[ -n "$id" ] || exit 0
dir="${XDG_STATE_HOME:-$HOME/.local/state}/herdr-root/$(printf '%s' "$HERDR_SOCKET_PATH" | cksum | cut -d' ' -f1)"
case $HERDR_PLUGIN_EVENT in
workspace.closed) rm -f "$dir/$id" ;;
workspace.created)
  [ -e "$dir/$id" ] && exit 0
  cwd=$("${HERDR_BIN_PATH:-herdr}" pane list | jq -r --arg w "$id" 'first(.result.panes[] | select(.workspace_id == $w) | .cwd) // empty')
  [ -n "$cwd" ] && mkdir -p "$dir" && printf '%s\n' "$cwd" >"$dir/$id" ;;
esac
