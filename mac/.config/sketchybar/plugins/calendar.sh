#!/usr/bin/env bash

# Source colors for consistent theming
source "$CONFIG_DIR/colors.sh"

# Get the next event in the coming 24 hours as "title|time".
# icalBuddy reads the calendar store directly; AppleScript's `tell application
# "Calendar"` launched Calendar.app on every update.
ICALBUDDY=/opt/homebrew/bin/icalBuddy
LOOKAHEAD_HOURS=24

get_next_event() {
  [[ -x $ICALBUDDY ]] || return 1
  local from to line title when date clock hour ampm day
  from=$(date '+%Y-%m-%d %H:%M:%S %z')
  to=$(date -v+${LOOKAHEAD_HOURS}H '+%Y-%m-%d %H:%M:%S %z')
  line=$("$ICALBUDDY" -nc -nrd -li 1 -b '' -ps '/|/' \
    -iep 'title,datetime' -po 'title,datetime' \
    -df '%Y-%m-%d' -tf '%H:%M' -eed \
    eventsFrom:"$from" to:"$to" | head -n 1)
  [[ -n $line ]] || return 1

  IFS='|' read -r title when <<<"$line"
  [[ $when =~ [0-9]{4}-[0-9]{2}-[0-9]{2} ]] && date=${BASH_REMATCH[0]} || date=$(date '+%Y-%m-%d')
  [[ $date == "$(date '+%Y-%m-%d')" ]] && day="" || day="Tomorrow "

  if [[ $when =~ ([0-9]{1,2}):([0-9]{2}) ]]; then
    hour=$((10#${BASH_REMATCH[1]}))
    ((hour < 12)) && ampm=AM || ampm=PM
    ((hour % 12 == 0)) && clock=12 || clock=$((hour % 12))
    echo "$title|${day}${clock}:${BASH_REMATCH[2]} $ampm"
  else
    echo "$title|${day}All day"
  fi
}

# Get calendar information
EVENT_INFO=$(get_next_event 2>/dev/null)

if [[ -z "$EVENT_INFO" ]]; then
  # No upcoming events
  ICON="󰸗"
  COLOR=$GREY
  LABEL="No Events"
else
  # Parse event information
  IFS='|' read -r event_title event_time <<<"$EVENT_INFO"

  # Set icon and color based on time
  if [[ "$event_time" == "Tomorrow"* ]]; then
    ICON="󰸗"
    COLOR=$ACCENT_QUATERNARY
  else
    ICON="󰃭"
    COLOR=$ACCENT_PRIMARY
  fi

  # Truncate long event titles
  if [[ ${#event_title} -gt 15 ]]; then
    event_title="${event_title:0:15}..."
  fi

  # sketchybar labels are single-line; a newline renders as a broken glyph.
  LABEL="$event_title · $event_time"
fi

# Update the Calendar item
sketchybar --set "$NAME" icon="$ICON" \
  icon.color="$COLOR" \
  label="$LABEL" \
  label.color=$WHITE \
  label.font="Hack Nerd Font Mono:Regular:12.0"
