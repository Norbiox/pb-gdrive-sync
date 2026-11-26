#!/ebrmain/bin/run_script -clear_screen -bitmap=ci_autosync_cloud
# Launcher: validates config, starts the background worker and returns to the UI.
# Launching again while a sync is running shows its status instead.

APP_DIR="/mnt/ext1/applications/gdrive-sync"
PID_FILE="/tmp/gdrive-sync.pid"
STATE_FILE="/tmp/gdrive-sync.state"
PLAN_FILE="/tmp/gdrive-sync.plan"
LOG="$APP_DIR/last-sync.log"
RESULT_FILE="$APP_DIR/last-result"

. "$APP_DIR/sync.cfg"

msg() {
	# Old busybox timeout syntax (-t) as used on PocketBook firmware
	timeout -t "${2:-3}" /ebrmain/bin/dialog 1 "" "$1" "OK" >/dev/null 2>&1
}

fail() {
	/ebrmain/bin/dialog 3 "" "GDrive Sync: $1" "OK" >/dev/null 2>&1
	exit 1
}

if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
	STATE=$(cat "$STATE_FILE" 2>/dev/null)
	if [ -f "$PLAN_FILE" ]; then
		. "$PLAN_FILE"
		ADDED=$(grep -c ": Copied" "$LOG" 2>/dev/null)
		REMOVED=$(grep -c ": Deleted$" "$LOG" 2>/dev/null)
		LEFT_COPY=$((TO_COPY - ${ADDED:-0}))
		LEFT_DEL=$((TO_DELETE - ${REMOVED:-0}))
		[ $LEFT_COPY -lt 0 ] && LEFT_COPY=0
		[ $LEFT_DEL -lt 0 ] && LEFT_DEL=0
		msg "W toku: $STATE. Do pobrania: $LEFT_COPY z $TO_COPY, do usuniecia: $LEFT_DEL z $TO_DELETE" 5
	else
		msg "W toku: $STATE" 4
	fi
	exit 0
fi

# Not running: show how the previous run ended and ask before starting a new one
if [ -f "$RESULT_FILE" ]; then
	LAST=$(cat "$RESULT_FILE")
	case "$LAST" in
		RUNNING*) LAST="poprzednia synchronizacja (start ${LAST#RUNNING }) zostala przerwana" ;;
		*) LAST="ostatnia synchronizacja: $LAST" ;;
	esac
	# Button numbers come back as the exit code: 1 = first button
	/ebrmain/bin/dialog 2 "" "GDrive Sync: $LAST. Uruchomic synchronizacje teraz?" "Tak" "Nie" >/dev/null 2>&1
	[ $? -eq 1 ] || exit 0
fi

case "$LOCAL" in
	/mnt/ext1/?*|/mnt/ext2/?*) ;;
	*) fail "LOCAL musi byc podfolderem /mnt/ext1 lub /mnt/ext2" ;;
esac
[ "$LOCAL" = "/mnt/ext1/applications" ] && fail "LOCAL nie moze byc folderem applications"
[ -x "$APP_DIR/rclone" ] || chmod +x "$APP_DIR/rclone" 2>/dev/null
[ -x "$APP_DIR/rclone" ] || fail "brak pliku rclone w $APP_DIR"
[ -f "$APP_DIR/rclone.conf" ] || fail "brak rclone.conf w $APP_DIR"

# Detach so the worker outlives this launcher; setsid may be missing in older busybox
if command -v setsid >/dev/null 2>&1; then
	setsid sh "$APP_DIR/worker.sh" </dev/null >/dev/null 2>&1 &
else
	sh "$APP_DIR/worker.sh" </dev/null >/dev/null 2>&1 &
fi

msg "Synchronizacja dziala w tle. Kliknij ponownie, aby zobaczyc status." 3
exit 0
