#!/bin/sh
set -eu
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/lib/common.sh"

if [ "${1:-}" = '--help' ]; then
    echo "Auf dem Zielserver als anderer Administrator: sudo sh $0 [SERVER]"
    exit 0
fi
[ "$#" -le 1 ] || die 'Zu viele Argumente; siehe --help.'
require_root
require_commands getent userdel pgrep cksum
ask_server "${1:-}"
if ! load_account; then
    die "Benutzer $username existiert nicht. Nichts geändert."
fi
[ "$account_marker" = "$marker" ] || die 'Kein passendes, durch dieses Repository angelegtes Konto; nichts geändert.'
case "$account_uid" in ''|*[!0-9]*) die 'Ungültige UID.' ;; esac
[ "$account_uid" -ge 1000 ] || die 'Systemkonto wird nicht entfernt.'
[ "$account_home" = "$home" ] && [ ! -L "$home" ] || die 'Unerwartetes Home-Verzeichnis; nichts geändert.'
if [ -e "$sudoers" ] || [ -L "$sudoers" ]; then
    [ ! -L "$sudoers" ] && [ "$(head -n 1 "$sudoers")" = "# $marker" ] || die 'Unbekannte sudoers-Datei; nichts geändert.'
fi
if pgrep -u "$account_uid" >/dev/null; then
    die 'Benutzer hat noch aktive Prozesse. Agent-Verbindungen beenden und als anderer Administrator erneut ausführen.'
else
    result=$?
    [ "$result" -eq 1 ] || die 'Prozessprüfung fehlgeschlagen; nichts geändert.'
fi
printf 'Entfernt %s, sein gesamtes Home %s und seine sudo-Regel.\n' "$username" "$home"
printf 'Zur Bestätigung den Benutzernamen eingeben: '
IFS= read -r confirmation || die 'Eingabe abgebrochen.'
[ "$confirmation" = "$username" ] || die 'Bestätigung stimmt nicht; nichts geändert.'
# Revoke elevated access first. Never force deletion or kill processes.
if [ -e "$sudoers" ]; then
    rm -- "$sudoers"
fi
userdel --remove "$username"
printf 'Zugang %s entfernt. Privaten Agentenschlüssel separat beim Agenten löschen.\n' "$username"
