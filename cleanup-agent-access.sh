#!/bin/sh
set -eu
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/lib/common.sh"

if [ "${1:-}" = '--help' ]; then
    echo "Auf dem Zielserver als anderer Administrator: sudo sh $0 [SERVER]"
    echo "Eigener Root-Agent: sudo -n sh $0 SERVER --self --confirm BENUTZERNAME"
    exit 0
fi
mode=normal
if [ "$#" -eq 4 ] && [ "$2" = '--self' ] && [ "$3" = '--confirm' ]; then
    mode=self
    confirmation=$4
else
    [ "$#" -le 1 ] || die 'Ungültige Argumente; siehe --help.'
fi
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
if [ "$mode" = self ]; then
    [ "$confirmation" = "$username" ] || die 'Bestätigung stimmt nicht; nichts geändert.'
    [ "${SUDO_USER:-}" = "$username" ] && [ "${SUDO_UID:-}" = "$account_uid" ] || die 'Selbst-Rückbau nur per sudo aus dem eigenen Agent-Konto erlaubt.'
    [ -f "$sudoers" ] || die 'Kein eigener Root-Zugang vorhanden; normalen Rückbau verwenden.'
    require_commands systemd-run systemctl loginctl usermod install mktemp
    [ -d /run/systemd/system ] || die 'Selbst-Rückbau benötigt einen laufenden systemd-Host.'
    work=$(mktemp -d /run/homelab-agent-cleanup.XXXXXX)
    chmod 700 "$work"
    if ! install -o root -g root -m 600 "$SCRIPT_DIR/lib/common.sh" "$work/common.sh" ||
       ! install -o root -g root -m 600 "$SCRIPT_DIR/lib/self-cleanup.sh" "$work/worker.sh"; then
        rm -rf -- "$work"
        die 'Vorbereitung des Root-Auftrags fehlgeschlagen; Konto unverändert.'
    fi
    if ! systemd-run --quiet --collect --unit="homelab-agent-cleanup-$username" \
        --on-active=5s --timer-property=AccuracySec=1s \
        --timer-property=RemainAfterElapse=no \
        --property=Type=oneshot --property=User=root --property=TimeoutStartSec=60s \
        /bin/sh "$work/worker.sh" "$server" "$username" "$account_uid"; then
        rm -rf -- "$work"
        die 'Root-Auftrag konnte nicht gestartet werden; Konto unverändert.'
    fi
    printf 'Selbst-Rückbau für %s geplant. SSH wird beendet; gesamtes Home wird gelöscht.\n' "$username"
    printf 'Ergebnis später als Administrator prüfen: sudo cat /var/lib/homelab-agent-access/%s-cleanup.status\n' "$username"
    echo 'Geplant bedeutet noch nicht erfolgreich abgeschlossen.'
    exit 0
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
