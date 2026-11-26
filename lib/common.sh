#!/bin/sh
# Shared, side-effect-free helpers. Scripts target Debian/Ubuntu/Raspberry Pi OS.

die() { printf 'Fehler: %s\n' "$*" >&2; exit 1; }

require_root() {
    [ "$(id -u)" -eq 0 ] || die 'Bitte auf dem Zielserver mit sudo ausführen.'
}

require_commands() {
    for command_name do
        command -v "$command_name" >/dev/null 2>&1 || die "Befehl fehlt: $command_name"
    done
}

set_identity() {
    # Accept a hostname/IPv4 or URL; path, scheme and optional port are not part
    # of the Linux account name. IPv6 literals are deliberately unsupported.
    server=${1#*://}
    server=${server%%/*}
    case "$server" in
        *:*)
            port=${server##*:}
            case "$port" in ''|*[!0-9]*) die 'Ungültiger Port / IPv6 nicht unterstützt.' ;; esac
            server=${server%:*}
            ;;
    esac
    server=$(printf '%s' "$server" | tr '[:upper:]' '[:lower:]')
    server=${server%.}
    case "$server" in
        ''|-*|.*|*..*|*[!a-z0-9.-]*) die 'Server als Hostname, IPv4 oder URL ohne Zugangsdaten angeben.' ;;
    esac
    suffix=$(printf '%s' "$server" | tr '.' '-')
    if [ "${#suffix}" -gt 26 ] || [ "$suffix" != "$server" ]; then
        checksum=$(printf '%s' "$server" | cksum)
        checksum=${checksum%% *}
        suffix="$(printf '%.14s' "$suffix")-$checksum"
    fi
    username="agent-$suffix"
    home="/home/$username"
    # GECOS must not contain ':' (passwd field separator).
    marker="homelab-agent-access/$server"
    sudoers="/etc/sudoers.d/$username"
}

ask_server() {
    if [ -n "${1:-}" ]; then
        set_identity "$1"
    else
        default_server=$(hostname -f 2>/dev/null || hostname)
        printf 'Servername/IP [%s]: ' "$default_server"
        IFS= read -r answer || die 'Eingabe abgebrochen.'
        set_identity "${answer:-$default_server}"
    fi
}

load_account() {
    account=$(getent passwd "$username") || return 1
    account_uid=$(printf '%s\n' "$account" | cut -d: -f3)
    account_marker=$(printf '%s\n' "$account" | cut -d: -f5)
    account_home=$(printf '%s\n' "$account" | cut -d: -f6)
}

set_public_key() {
    # Inline public key is preferred; an existing .pub file also remains valid.
    key=$1
    case "$key" in
        ssh-*\ *|ecdsa-*\ *|sk-*\ *) ;;
        *) if [ -f "$key" ]; then key=$(cat -- "$key"); fi ;;
    esac
    [ "$(printf '%s\n' "$key" | awk 'NF {n++} END {print n+0}')" -eq 1 ] || die 'Genau einen öffentlichen Schlüssel angeben.'
    key=$(printf '%s\n' "$key" | awk 'NF {print}')
    case "$key" in
        ssh-ed25519\ *|ssh-rsa\ *|ecdsa-sha2-nistp256\ *|ecdsa-sha2-nistp384\ *|ecdsa-sha2-nistp521\ *|sk-ssh-ed25519@openssh.com\ *|sk-ecdsa-sha2-nistp256@openssh.com\ *) ;;
        *) die 'Nur ein öffentlicher Schlüssel ohne vorangestellte Optionen ist erlaubt.' ;;
    esac
    printf '%s\n' "$key" | ssh-keygen -lf /dev/stdin >/dev/null 2>&1 || die 'Ungültiger öffentlicher SSH-Schlüssel.'
}
