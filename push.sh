#!/usr/bin/env bash
# Renders the app and pushes it to the Tidbyt. The server's run.sh fetches this file from
# GitHub every 10 minutes and runs it on every timer tick, so edits here reach the server
# without logging in.
set -euo pipefail
APP_DIR=/opt/path-tidbyt
WORK="${STATE_DIRECTORY:-/tmp}"
"$APP_DIR/pixlet" render "$WORK/path_trains.star" -o "$WORK/path.webp"
"$APP_DIR/pixlet" push --api-token "$TIDBYT_API_TOKEN" --installation-id pathtrains "$TIDBYT_DEVICE_ID" "$WORK/path.webp"
