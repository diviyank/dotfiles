#!/bin/sh
# Relays spotify_player hook events to the celestia shell as a distributed notification.
exec osascript -l JavaScript -e '
ObjC.import("Foundation")
function run(argv) {
    $.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately(
        "local.celestia.shell.spotify-player", $(), $({ args: argv }), true)
}' "$@"
