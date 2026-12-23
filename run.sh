#!/bin/bash

set -m

# The app's main processes. Chromium's children carry a --type and don't count,
# except the relauncher: between two apps it is all there is.
app_pids() {
  pgrep -af '^[^ ]*/FeelingSurfViewer( |$)' \
    | awk '!/ --type=/ || / --type=relauncher/ { print $1 }'
}

# Chromium children left behind by a killed app, now children of this script.
orphan_pids() {
  pgrep -P $$ -af -- ' --type=' | awk '!/ --type=relauncher/ { print $1 }'
}

stopped=0
trap 'stopped=1; kill -TERM $(app_pids) 2>/dev/null' TERM INT

rm -f /tmp/.X99-lock

# -noreset: Xvfb otherwise resets once the old app's last process is gone, which
# can disconnect the app that replaces it.
/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -nolisten unix -noreset &
XVFB_PID=$!

sleep 1

export DISPLAY=":99"
export healthcheck=true
export healthcheck_port=3000

[ $stopped = 1 ] && exit 0

# Not exec: PID 1 can't kill itself, which a frozen app does to restart, and
# the container ends with PID 1, taking the restarted app with it.
/usr/bin/FeelingSurfViewer \
  --disable-dev-shm-usage \
  --no-sandbox \
  --use-gl=angle \
  --use-angle=swiftshader &
[ $stopped = 1 ] && kill -TERM $! 2>/dev/null
wait $!
status=$?

while [ -n "$(app_pids)" ]; do
  # A restarted app's own status can't be read: it isn't a job of this shell.
  status=1
  kill -KILL $(orphan_pids) 2>/dev/null
  sleep 1 &
  wait $!
  [ $stopped = 1 ] && kill -TERM $(app_pids) 2>/dev/null
done

kill -TERM $XVFB_PID 2>/dev/null
[ $stopped = 1 ] && exit 0
exit $status
