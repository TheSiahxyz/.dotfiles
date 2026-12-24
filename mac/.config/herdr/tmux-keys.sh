#!/bin/sh
# Helper for config.toml: tmux-style actions that herdr has no built-in action for.
# Usage: tmux-keys.sh nav|resize|swap|move left|down|up|right
#        tmux-keys.sh break|break-bg|kill-other-panes|kill-other-tabs
#        tmux-keys.sh last-tab|last-workspace   (recorded by the tmux-last plugin)
#        tmux-keys.sh workspace-up|workspace-down   (reorder the sidebar)
#        tmux-keys.sh url                       (run as a popup)
#        tmux-keys.sh pick                      (run as a popup; like tmux-fingers)
#        tmux-keys.sh join right|down           (run as a popup; pull another tab's focused pane in here)
PATH=/opt/homebrew/bin:/usr/local/bin:$PATH # herdr may start without the Homebrew path
h=${HERDR_BIN_PATH:-herdr}
pane=$HERDR_ACTIVE_PANE_ID
tab=$HERDR_ACTIVE_TAB_ID
ws=$HERDR_ACTIVE_WORKSPACE_ID
[ -n "$pane" ] || exit 0

in_vim() {
  "$h" pane process-info --pane "$pane" |
    jq -e 'any(.result.process_info.foreground_processes[]?; .name | test("^g?(view|n?vim?x?)(diff)?$"))' >/dev/null
}

last="${XDG_RUNTIME_DIR:-$HOME/.cache}/herdr-last/$(printf '%s' "$HERDR_SOCKET_PATH" | cksum | cut -d' ' -f1)"

# Reverse the lines, dropping short ones and duplicates
newest_first() {
  awk '{ l[NR] = $0 } END { for (i = NR; i > 0; i--) if (length(l[i]) > 2 && !seen[l[i]]++) print l[i] }'
}

if [ "$1" = url ]; then
  urls=$("$h" pane read "$pane" --source recent-unwrapped --lines 2000 |
    perl -nle 'print $& while m!(?:https?|ftp|file)://[^\][:space:]<>"\x27`)}|]+!g' | sed 's/[.,;:!?]*$//' | newest_first)
  [ -n "$urls" ] || { echo "No URLs in this pane"; sleep 1; exit 0; }
  printf '%s\n' "$urls" | fzf --multi --reverse --prompt 'open> ' | while read -r u; do
    open "$u"
  done
  exit 0
fi

if [ "$1" = pick ]; then
  # URLs, UUIDs, IPs, hashes, paths and file names (with :line:col), newest first
  items=$("$h" pane read "$pane" --source recent-unwrapped --lines 500 |
    perl -nle 'print $& while m!(?:https?|ftp|file)://[^\][:space:]<>"\x27`)}|]+|\b[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\b|\b\d{1,3}(?:\.\d{1,3}){3}(?::\d+|/\d+)?\b|(?<\![\w/.~-])(?:~|\.{1,2})?/?(?:[\w.@%+-]+/)+[\w.@%+-]*(?::\d+){0,2}|(?<\![\w/.~-])~?/[\w.@%+-]+(?::\d+){0,2}|\b0x[0-9a-fA-F]+\b|\b(?=[a-f]*\d)[0-9a-f]{7,64}\b|(?<\![\w/.-])[\w-][\w.-]*\.[A-Za-z]\w{0,9}(?::\d+){0,2}!g' |
    sed 's/[.,;:!?]*$//' | newest_first)
  [ -n "$items" ] || { echo "Nothing to pick in this pane"; sleep 1; exit 0; }
  out=$(printf '%s\n' "$items" | fzf --multi --reverse --expect ctrl-o --prompt 'pick> ' --header 'enter: copy   ctrl-o: open   tab: select several') || exit 0
  key=$(printf '%s\n' "$out" | head -n 1)
  picked=$(printf '%s\n' "$out" | tail -n +2)
  if [ "$key" = ctrl-o ]; then
    cd "${HERDR_ACTIVE_PANE_CWD:-$HOME}" || exit 0
    printf '%s\n' "$picked" | while read -r x; do
      case $x in "~/"*) x=$HOME/${x#"~/"} ;; esac
      case $x in *://*) ;; *) [ -e "$x" ] || x=$(printf '%s' "$x" | sed -E 's/(:[0-9]+){1,2}$//') ;; esac
      open "$x"
    done
  else
    printf '%s' "$picked" | pbcopy
  fi
  exit 0
fi

if [ "$1" = join ]; then
  tabs=$({ "$h" workspace list; "$h" tab list; } | jq -rs --arg t "$tab" --arg w "$ws" '
    (.[0].result.workspaces | map({(.workspace_id): .label}) | add) as $names
    | .[1].result.tabs | map(select(.tab_id != $t)) | sort_by(.workspace_id != $w)[]
    | [.tab_id, "\($names[.workspace_id]) / \(.number): \(.label)  (\(.pane_count) panes)"] | @tsv')
  [ -n "$tabs" ] || { echo "No other tabs"; sleep 1; exit 0; }
  src=$(printf '%s\n' "$tabs" | fzf --reverse --delimiter '\t' --with-nth 2 --prompt "join $2> " | cut -f 1)
  [ -n "$src" ] || exit 0
  any=$("$h" pane list | jq -r --arg t "$src" 'first(.result.panes[] | select(.tab_id == $t) | .pane_id)')
  id=$("$h" pane layout --pane "$any" | jq -r '.result.layout.focused_pane_id // empty')
  "$h" pane move "${id:-$any}" --tab "$tab" --target-pane "$pane" --split "$2" --focus >/dev/null || sleep 2
  exit 0
fi

case $2 in
left) letter=h ;;
down) letter=j ;;
up) letter=k ;;
right) letter=l ;;
esac

case $1 in
nav)
  if in_vim; then "$h" pane send-keys "$pane" "ctrl+$letter"
  else "$h" pane focus --direction "$2" --pane "$pane"; fi ;;
resize)
  if in_vim; then "$h" pane send-keys "$pane" "ctrl+$2"
  else "$h" pane resize --direction "$2" --amount 0.02 --pane "$pane"; fi ;;
swap)
  if in_vim; then "$h" pane send-keys "$pane" "ctrl+alt+$letter"
  else "$h" pane swap --direction "$2" --pane "$pane"; fi ;;
move)
  target=$("$h" pane neighbor --direction "$2" --pane "$pane" | jq -r '.. | .neighbor_pane_id? // empty' | head -n 1)
  [ -n "$target" ] || exit 0
  case $2 in up | down) split=right ;; *) split=down ;; esac
  # herdr refuses moves within one tab, so go through a temporary tab
  moved=$("$h" pane move "$pane" --new-tab --no-focus | jq -r '.result.move_result.pane.pane_id // empty')
  "$h" pane move "${moved:-$pane}" --tab "$tab" --target-pane "$target" --split "$split" --focus ;;
break) "$h" pane move "$pane" --new-tab --focus ;;
break-bg) "$h" pane move "$pane" --new-tab --no-focus ;;
kill-other-panes)
  "$h" pane list | jq -r --arg t "$tab" --arg p "$pane" '.result.panes[] | select(.tab_id == $t and .pane_id != $p) | .pane_id' |
    while read -r id; do "$h" pane close "$id"; done ;;
kill-other-tabs)
  "$h" tab list | jq -r --arg w "$ws" --arg t "$tab" '.result.tabs[] | select(.workspace_id == $w and .tab_id != $t) | .tab_id' |
    while read -r id; do "$h" tab close "$id"; done ;;
last-tab) id=$(cat "$last/tab-$ws.prev" 2>/dev/null) && "$h" tab focus "$id" ;;
last-workspace) id=$(cat "$last/workspace.prev" 2>/dev/null) && "$h" workspace focus "$id" ;;
workspace-up | workspace-down)
  # No CLI command for this, so call workspace.move_block on the socket
  "$h" workspace list | jq -c --arg w "$ws" --arg step "$1" '
    [.result.workspaces[].workspace_id] as $ids | ($ids | index($w)) as $i
    | (if $step == "workspace-up" then $i - 1 else $i + 2 end) as $at
    | if $i == null or $at < 0 or $at > ($ids | length) then empty else
        {id: "reorder", method: "workspace.move_block",
         params: ({workspace_ids: [$w]} + if $ids[$at] then {before_workspace_id: $ids[$at]} else {} end)}
      end' |
    perl -MIO::Socket::UNIX -e '
      my $req = <STDIN> // exit;
      my $s = IO::Socket::UNIX->new(Peer => $ENV{HERDR_SOCKET_PATH}) or die $!;
      alarm 3; print $s $req; $s->flush; print scalar <$s>;' ;;
esac >/dev/null
