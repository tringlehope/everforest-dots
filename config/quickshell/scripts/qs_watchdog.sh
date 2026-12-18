#!/usr/bin/env bash
exec 9>/tmp/qs_watchdog.lock
flock -n 9 || exit 0

start_qs() {
    if ! pgrep -x "qs|quickshell" >/dev/null 2>&1; then
        quickshell 9>&- > /tmp/qs.log 2>&1 &
    fi
}

start_qs

while true; do
    sleep 3
    start_qs
done
