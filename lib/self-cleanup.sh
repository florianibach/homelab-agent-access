#!/bin/sh
# Internal worker, copied into a root-only /run directory before scheduling.
set -eu
WORK_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$WORK_DIR/common.sh"
require_root
[ "$#" -eq 3 ] || die 'Interner Aufruf mit drei Argumenten erforderlich.'
set_identity "$1"
[ "$username" = "$2" ] || die 'Benutzername stimmt nicht überein.'
expected_uid=$3
# Never run this worker straight from a checkout.
case "$WORK_DIR" in /run/homelab-agent-cleanup.*) ;; *) die 'Ungültiges Arbeitsverzeichnis.' ;; esac
[ ! -L "$WORK_DIR" ] && [ "$(stat -c '%u:%a' "$WORK_DIR")" = '0:700' ] || die 'Unsicheres Arbeitsverzeichnis.'
state_dir=/var/lib/homelab-agent-access
[ ! -L "$state_dir" ] || die 'Unsicheres Statusverzeichnis.'
install -d -o root -g root -m 700 "$state_dir"
status_file="$state_dir/$username-cleanup.status"
[ ! -L "$status_file" ] || die 'Unsichere Statusdatei.'
umask 077
finish() {
    result=$?
    trap - 0 HUP INT TERM
    if [ "$result" -eq 0 ]; then outcome=success; else outcome=failed; fi
    printf '%s user=%s uid=%s exit=%s time=%s\n' "$outcome" "$username" "$expected_uid" "$result" "$(date -u +%FT%TZ)" > "$status_file"
    rm -rf -- "$WORK_DIR"
    exit "$result"
}
trap finish 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
printf 'running user=%s uid=%s\n' "$username" "$expected_uid" > "$status_file"
load_account || die 'Konto vor Ausführung verschwunden; manuell prüfen.'
[ "$account_uid" = "$expected_uid" ] && [ "$account_uid" -ge 1000 ] || die 'UID hat sich geändert.'
[ "$account_marker" = "$marker" ] && [ "$account_home" = "$home" ] || die 'Kontodaten haben sich geändert.'
[ "$(readlink -f "$home")" = "$home" ] && [ ! -L "$home/.ssh" ] || die 'Unsicherer Home-Pfad.'
[ -f "$sudoers" ] && [ ! -L "$sudoers" ] && [ "$(head -n 1 "$sudoers")" = "# $marker" ] || die 'Root-Regel hat sich geändert.'

# Prevent new logins, revoke the public key and sudo, then close this user's
# sessions. The independent root service is outside the user's session scope.
usermod --lock --expiredate 1970-01-02 "$username"
rm -f -- "$home/.ssh/authorized_keys"
rm -- "$sudoers"
if ! loginctl terminate-user "$account_uid"; then
    # No login session is also possible; pgrep below is the decisive check.
    echo 'Keine beendbare Login-Sitzung; verbleibende Prozesse werden geprüft.'
fi
attempt=0
while pgrep -u "$account_uid" >/dev/null; do
    attempt=$((attempt + 1))
    [ "$attempt" -lt 10 ] || die 'Prozesse verbleiben; Zugang widerrufen, Konto muss manuell entfernt werden.'
    sleep 1
done
# pgrep errors must not be mistaken for an empty process list.
if pgrep -u "$account_uid" >/dev/null; then
    die 'Neue Prozesse erkannt; keine Kontolöschung.'
else
    [ "$?" -eq 1 ] || die 'Prozessprüfung fehlgeschlagen.'
fi
userdel --remove "$username"
if getent passwd "$username" >/dev/null; then
    die 'Konto besteht weiterhin.'
else
    [ "$?" -eq 2 ] || die 'Abschließende Kontoprüfung fehlgeschlagen.'
fi
[ ! -e "$home" ] && [ ! -L "$home" ] || die 'Home besteht weiterhin.'
[ ! -e "$sudoers" ] && [ ! -L "$sudoers" ] || die 'sudo-Regel besteht weiterhin.'
echo 'Konto, Home und sudo-Regel erfolgreich entfernt.'
