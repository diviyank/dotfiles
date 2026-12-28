#!/usr/bin/env bash
# Registers every Steam game with gamemode, so no per-game launch option is needed

declare -A registered

while sleep 5; do
    for pid in $(pgrep -f 'reaper SteamLaunch AppId='); do
        [[ -v registered[$pid] ]] || { gamemoded -r"$pid" >/dev/null && registered[$pid]=1; }
    done
    for pid in "${!registered[@]}"; do
        kill -0 "$pid" 2>/dev/null || unset "registered[$pid]"
    done
done
