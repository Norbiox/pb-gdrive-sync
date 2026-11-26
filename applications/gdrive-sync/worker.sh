#!/bin/sh
# Background worker: one-way mirror of a Google Drive folder to the device via rclone.
# Started by "GDrive Sync.app"; the launcher returns to the UI immediately.

APP_DIR="/mnt/ext1/applications/gdrive-sync"
RCLONE="$APP_DIR/rclone"
CONF="$APP_DIR/rclone.conf"
LOG="$APP_DIR/last-sync.log"
PID_FILE="/tmp/gdrive-sync.pid"
STATE_FILE="/tmp/gdrive-sync.state"
WIFI_FLAG="/tmp/gdrive-sync-wifi"
PLAN_FILE="/tmp/gdrive-sync.plan"
PLAN_LOG="/tmp/gdrive-sync-plan.log"
# Survives reboot, so the launcher can show the last result or detect an interrupted run
RESULT_FILE="$APP_DIR/last-result"
# Full sync attempts; each one re-checks Wi-Fi, so a run survives the reader going to sleep
ATTEMPTS=5

. "$APP_DIR/sync.cfg"

echo $$ > "$PID_FILE"
rm -f "$PLAN_FILE" "$PLAN_LOG"

log() {
	echo "$(date '+%F %T') [worker] $1" >> "$LOG"
}

state() {
	echo "$1" > "$STATE_FILE"
	log "state: $1"
}

notify() {
	# Auto-closing so it never blocks the reader if it pops up over another app
	timeout -t "${2:-5}" /ebrmain/bin/dialog "${3:-1}" "" "$1" "OK" >/dev/null 2>&1
}

net_connected() {
	# Interface name differs between models (eth0 / wlan0), so accept any non-loopback IPv4
	ifconfig 2>/dev/null | grep "inet addr" | grep -vq "127.0.0.1"
}

network_up() {
	net_connected && return 0
	touch "$WIFI_FLAG"
	/ebrmain/bin/netagent net on >/dev/null 2>&1
	/ebrmain/bin/netagent connect >/dev/null 2>&1
	i=0
	while [ $i -lt 30 ]; do
		net_connected && return 0
		sleep 1
		i=$((i + 1))
	done
	return 1
}

wifi_restore() {
	if [ -f "$WIFI_FLAG" ]; then
		rm -f "$WIFI_FLAG"
		[ "$WIFI_OFF_AFTER" = "1" ] && /ebrmain/bin/netagent net off >/dev/null 2>&1
	fi
}

finish() {
	wifi_restore
	rm -f "$PID_FILE"
	echo "$1" > "$STATE_FILE"
	echo "$(date '+%F %H:%M') $1" > "$RESULT_FILE"
	log "finished: $1"
	notify "GDrive Sync: $1" 6 "$2"
	exit 0
}

: > "$LOG"
echo "RUNNING $(date '+%F %H:%M')" > "$RESULT_FILE"
# Killed (not SIGKILL): still turn Wi-Fi off and record the interruption
trap 'finish "przerwano, uruchom ponownie aby dokonczyc" 3' TERM INT HUP
log "start, REMOTE=$REMOTE LOCAL=$LOCAL"
log "rclone version: $("$RCLONE" version 2>&1 | head -1)"
mkdir -p "$LOCAL"

state "Laczenie z Wi-Fi"
network_up || finish "blad: brak polaczenia z Wi-Fi" 3

# Go binaries don't see the device's CA store
[ -f "$APP_DIR/cacert.pem" ] && export SSL_CERT_FILE="$APP_DIR/cacert.pem"

LISTING="/tmp/gdrive-sync-listing.tsv"
BL_CSV="/tmp/gdrive-sync-blacklist.csv"
FILES="/tmp/gdrive-sync-files.txt"

# FAT32 cannot store these characters; rclone swaps them for look-alike Unicode
FAT_ENC="Slash,LtGt,DoubleQuote,Colon,Question,Asterisk,Pipe,BackSlash,Ctl,RightSpace,RightPeriod,InvalidUtf8,Dot"

# --files-from + --delete-excluded: the device folder becomes an exact mirror of the selected list
run_sync() {
	"$RCLONE" sync "$REMOTE" "$LOCAL" \
		--config "$CONF" \
		--files-from "$FILES" \
		--delete-excluded \
		--drive-skip-gdocs \
		--local-encoding "$FAT_ENC" \
		--modify-window 2s \
		--transfers 2 \
		--checkers 4 \
		--use-mmap \
		--stats 0 \
		"$@"
}

# Select files: everything in REMOTE minus blacklist minus PDFs that have an EPUB twin.
# Any failure aborts: an empty or partial list would delete books from the device.
state "Pobieranie listy ksiazek"
"$RCLONE" lsf -R --config "$CONF" --drive-skip-gdocs --format ip --separator "	" "$REMOTE" > "$LISTING" 2>>"$LOG" \
	|| finish "blad: nie mozna pobrac listy z $REMOTE" 3
"$RCLONE" cat --config "$CONF" --drive-export-formats csv "$BLACKLIST" > "$BL_CSV" 2>>"$LOG" \
	|| finish "blad: nie mozna pobrac blacklisty $BLACKLIST" 3
awk -f "$APP_DIR/mkfilelist.awk" "$BL_CSV" "$LISTING" > "$FILES" \
	|| finish "blad: nie mozna zbudowac listy plikow" 3
[ -s "$FILES" ] || finish "blad: pusta lista plikow, nic nie zmieniono" 3
log "remote entries: $(wc -l < "$LISTING"), blacklist links: $(grep -c "drive.google.com" "$BL_CSV"), selected: $(wc -l < "$FILES")"

# Dry run has no --max-delete so it counts every deletion; uses the same comparison as the real sync, so its counts match what will happen
state "Sprawdzanie zmian"
run_sync --dry-run --log-level NOTICE --log-file "$PLAN_LOG"
TO_COPY=$(grep -c "Skipped copy as --dry-run" "$PLAN_LOG" 2>/dev/null)
TO_DELETE=$(grep -c "Skipped delete as --dry-run" "$PLAN_LOG" 2>/dev/null)
echo "TO_COPY=${TO_COPY:-0} TO_DELETE=${TO_DELETE:-0}" > "$PLAN_FILE"
log "plan: copy=${TO_COPY:-0} delete=${TO_DELETE:-0}"

# Stop before touching anything: --max-delete alone would copy new files but keep the old ones
if [ "${TO_DELETE:-0}" -gt "$MAX_DELETE" ]; then
	finish "przerwano: do usuniecia $TO_DELETE plikow (limit $MAX_DELETE). Zwieksz MAX_DELETE w sync.cfg" 3
fi

# After sleep the process resumes with Wi-Fi gone: reconnect and run again.
# Each attempt only fetches what is still missing.
n=1
while :; do
	state "Synchronizacja z Google Drive (proba $n z $ATTEMPTS)"
	run_sync --max-delete "$MAX_DELETE" --log-level INFO --log-file "$LOG"
	RC=$?
	log "rclone exit code: $RC"
	[ $RC -eq 0 ] || [ $RC -eq 7 ] || [ $n -ge $ATTEMPTS ] && break   # 7 = fatal (e.g. max-delete), retry won't help
	n=$((n + 1))
	state "Ponowne laczenie z Wi-Fi"
	network_up || sleep 30
done

ADDED=$(grep -c ": Copied" "$LOG" 2>/dev/null)
REMOVED=$(grep -c ": Deleted$" "$LOG" 2>/dev/null)
sync

# Trigger library rescan without reboot. Pattern from Syncthing-for-PocketBook:
# launching scanner.app kicks the system scanner; the user-level copy is then killed.
if [ "${ADDED:-0}" -gt 0 ] || [ "${REMOVED:-0}" -gt 0 ]; then
	state "Odswiezanie Biblioteki"
	/ebrmain/bin/scanner.app >/dev/null 2>&1 &
	sleep 3
	killall scanner.app >/dev/null 2>&1
fi

if [ $RC -ne 0 ]; then
	finish "blad rclone ($RC), szczegoly w gdrive-sync/last-sync.log" 3
fi
finish "gotowe ($(date '+%H:%M')). Pobrano: ${ADDED:-0}, usunieto: ${REMOVED:-0}" 1
