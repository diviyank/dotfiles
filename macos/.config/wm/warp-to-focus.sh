#!/bin/sh
# Put the cursor on the window the keyboard just focused, so that
# focus_follows_mouse keeps it. Replaces yabai's mouse_follows_focus, which is off
# because it also warps on focus changes an app makes by itself (Orion's hidden
# "Orion Preview" window steals focus on every click and dragged the cursor along).
#
# Target: the focused window if it is on the visible space of the focused display,
# else that space's first window, else the display's centre. The cursor is left
# alone when it is already inside the target.
# Usage: warp-to-focus.sh [window-id]
set -u

YABAI=/opt/homebrew/bin/yabai
JQ=/usr/bin/jq
WARP="$HOME/.local/bin/warp-cursor"

space=$("$YABAI" -m query --spaces --space) || exit 1

if [ -n "${1:-}" ]; then
    frame=$("$YABAI" -m query --windows --window "$1" | "$JQ" -c '.frame')
else
    frame=$("$YABAI" -m query --windows --space | "$JQ" -c --argjson s "$space" '
        [ .[] | select(."is-visible" and (."is-minimized" | not)) ] as $ws
        | (($ws | map(select(."has-focus")) | .[0])
           // ($ws | map(select(.id == $s."first-window")) | .[0])
           // null) | .frame // empty')
fi

[ -n "$frame" ] && [ "$frame" != "null" ] || frame=$("$YABAI" -m query --displays --display | "$JQ" -c '.frame')

target=$("$JQ" -rn --argjson f "$frame" --argjson m "$("$WARP" --get 2>/dev/null || echo null)" '
    if $m != null and $m.x >= $f.x and $m.x < $f.x + $f.w and $m.y >= $f.y and $m.y < $f.y + $f.h
    then empty
    else "\($f.x + $f.w / 2 | floor) \($f.y + $f.h / 2 | floor)"
    end')

[ -n "$target" ] || exit 0
# shellcheck disable=SC2086 # "x y" splits into the two arguments on purpose.
exec "$WARP" $target
