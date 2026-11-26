#!/bin/sh
set -eu
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$SCRIPT_DIR/lib/common.sh"

if [ "${1:-}" = '--help' ]; then
    echo "Auf dem Zielserver: sudo sh $0 [SERVER] ['PUBLIC_KEY_TEXT' oder PUBLIC_KEY_DATEI]"
    exit 0
fi
[ "$#" -le 2 ] || die 'Zu viele Argumente; siehe --help.'
require_root
require_commands getent useradd userdel install ssh-keygen visudo mktemp cksum
ask_server "${1:-}"
if load_account; then
    die "Benutzer $username existiert bereits. Nichts geändert; erst klären, ob er entfernt werden darf."
fi
[ ! -e "$home" ] && [ ! -L "$home" ] || die "Home-Pfad existiert bereits: $home"
[ ! -e "$sudoers" ] && [ ! -L "$sudoers" ] || die "sudoers-Datei existiert bereits: $sudoers"

key_input=${2:-}
if [ -z "$key_input" ]; then
    printf 'Öffentlichen SSH-Schlüssel als Text einfügen (oder .pub-Dateipfad): '
    IFS= read -r key_input || die 'Eingabe abgebrochen.'
fi
set_public_key "$key_input"

printf 'Benutzer: %s (Server: %s)\n' "$username" "$server"
printf 'Vollen Root-Zugriff ohne sudo-Passwort erlauben? [j/N]: '
IFS= read -r answer || die 'Eingabe abgebrochen.'
case "$answer" in
    j|J|ja|Ja|JA|y|Y|yes|YES) root_access=yes ;;
    ''|n|N|nein|Nein|NEIN|no|NO) root_access=no ;;
    *) die 'Bitte j oder n eingeben; nichts geändert.' ;;
esac

created=no
temp_sudoers=''
rollback() {
    status=$?
    trap - 0 HUP INT TERM
    [ -z "$temp_sudoers" ] || rm -f -- "$temp_sudoers"
    if [ "$status" -ne 0 ] && [ "$created" = yes ]; then
        rm -f -- "$sudoers"
        if ! userdel --remove "$username"; then
            printf 'WARNUNG: Unvollständige Einrichtung; Benutzer %s manuell prüfen!\n' "$username" >&2
        fi
    fi
    exit "$status"
}
trap rollback 0
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# Locked password; SSH authentication uses only the supplied public key.
useradd --create-home --home-dir "$home" --user-group --shell /bin/sh --comment "$marker" "$username"
created=yes
if [ "$root_access" = yes ]; then
    echo 'WARNUNG: Dieser Zugang erhält uneingeschränkte Root-Rechte.'
    temp_sudoers=$(mktemp /etc/sudoers.d/.agent-access.XXXXXX)
    printf '# %s\n%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$marker" "$username" > "$temp_sudoers"
    chmod 440 "$temp_sudoers"
    visudo -cf "$temp_sudoers"
    install -o root -g root -m 440 "$temp_sudoers" "$sudoers"
fi
install -d -o "$username" -g "$username" -m 700 "$home/.ssh"
# No SSH forwarding, PTY, agent forwarding or user rc; commands still work.
printf 'restrict %s\n' "$key" > "$home/.ssh/authorized_keys"
chown "$username:$username" "$home/.ssh/authorized_keys"
chmod 600 "$home/.ssh/authorized_keys"
printf '\nFertig: %s@%s; Root-Zugriff: %s\n' "$username" "$server" "$root_access"
echo 'Serveridentität vor dem Verbinden anhand dieses Fingerprints prüfen:'
if [ -f /etc/ssh/ssh_host_ed25519_key.pub ]; then
    ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub || echo 'Host-Fingerprint bitte manuell prüfen.'
else
    echo 'Kein ED25519-Hostschlüssel gefunden; vorhandenen Hostschlüssel manuell prüfen.'
fi
