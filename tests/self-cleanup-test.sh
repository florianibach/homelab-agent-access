#!/bin/sh
# Fully simulated lifecycle: all system paths point inside a temporary fixture.
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' 0
export fixture
REAL_INSTALL=$(command -v install)
export REAL_INSTALL
mkdir -p "$fixture/repo/lib" "$fixture/bin" "$fixture/etc/sudoers.d" \
    "$fixture/run/systemd/system" "$fixture/home"
for source in cleanup-agent-access.sh lib/common.sh lib/self-cleanup.sh; do
    sed -e "s|/etc/sudoers.d|$fixture/etc/sudoers.d|g" \
        -e "s|/var/lib/homelab-agent-access|$fixture/state|g" \
        -e "s|/run/|$fixture/run/|g" \
        -e "s|/home/|$fixture/home/|g" \
        "$ROOT/$source" > "$fixture/repo/$source"
done
cat > "$fixture/bin/id" <<'EOF'
#!/bin/sh
echo 0
EOF
cat > "$fixture/bin/getent" <<'EOF'
#!/bin/sh
[ "$*" = 'passwd agent-srv003' ] || exit 99
if [ -f "$fixture/account" ]; then cat "$fixture/account"; else exit 2; fi
EOF
cat > "$fixture/bin/install" <<'EOF'
#!/bin/sh
# Only ownership is simulated, so tests also run as an unprivileged developer.
if [ "$1" = '-o' ]; then shift 4; fi
if [ "$1" = '-d' ]; then
    shift
    if [ "$1" = '-o' ]; then shift 4; fi
    exec "$REAL_INSTALL" -d "$@"
fi
exec "$REAL_INSTALL" "$@"
EOF
cat > "$fixture/bin/stat" <<'EOF'
#!/bin/sh
[ "$1" = '-c' ] && [ "$2" = '%u:%a' ] || exit 99
echo '0:700'
EOF
cat > "$fixture/bin/systemd-run" <<'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$fixture/queue-args"
for argument do
    case "$argument" in */worker.sh) printf '%s\n' "$argument" > "$fixture/worker" ;; esac
done
EOF
cat > "$fixture/bin/systemctl" <<'EOF'
#!/bin/sh
exit 99
EOF
cat > "$fixture/bin/usermod" <<'EOF'
#!/bin/sh
[ "$*" = '--lock --expiredate 1970-01-02 agent-srv003' ] || exit 99
touch "$fixture/revoked"
EOF
cat > "$fixture/bin/loginctl" <<'EOF'
#!/bin/sh
[ "$*" = 'terminate-user 1001' ] || exit 99
touch "$fixture/terminated"
EOF
cat > "$fixture/bin/pgrep" <<'EOF'
#!/bin/sh
[ "$*" = '-u 1001' ] || exit 99
[ -f "$fixture/busy" ] && exit 0
exit 1
EOF
cat > "$fixture/bin/sleep" <<'EOF'
#!/bin/sh
exit 0
EOF
cat > "$fixture/bin/userdel" <<'EOF'
#!/bin/sh
[ "$*" = '--remove agent-srv003' ] || exit 99
rm -- "$fixture/account"
rm -rf -- "$fixture/home/agent-srv003"
EOF
chmod +x "$fixture/bin/"*
export PATH="$fixture/bin:$PATH"
prepare() {
    mkdir -p "$fixture/home/agent-srv003/.ssh"
    echo public-test-fixture > "$fixture/home/agent-srv003/.ssh/authorized_keys"
    printf 'agent-srv003:x:1001:1001:homelab-agent-access/srv003:%s/home/agent-srv003:/bin/sh\n' "$fixture" > "$fixture/account"
    printf '# homelab-agent-access/srv003\nagent-srv003 ALL=(ALL:ALL) NOPASSWD: ALL\n' > "$fixture/etc/sudoers.d/agent-srv003"
}
prepare
if SUDO_USER=agent-srv003 SUDO_UID=1001 sh "$fixture/repo/cleanup-agent-access.sh" srv003 --self --confirm wrong-user > "$fixture/out" 2>&1; then exit 1; fi
grep -q 'Bestätigung stimmt nicht' "$fixture/out"
if SUDO_USER=someone-else SUDO_UID=1002 sh "$fixture/repo/cleanup-agent-access.sh" srv003 --self --confirm agent-srv003 > "$fixture/out" 2>&1; then exit 1; fi
grep -q 'eigenen Agent-Konto' "$fixture/out"
[ ! -f "$fixture/worker" ]
SUDO_USER=agent-srv003 SUDO_UID=1001 sh "$fixture/repo/cleanup-agent-access.sh" srv003 --self --confirm agent-srv003 > "$fixture/out"
grep -q -- '--on-active=5s' "$fixture/queue-args"
grep -q -- '--property=User=root' "$fixture/queue-args"
[ -f "$fixture/account" ] # Scheduling alone has not deleted anything.
worker=$(cat "$fixture/worker")
# Changing the expected identity aborts without revoking the actual account.
if sh "$worker" srv003 agent-srv003 1002 > "$fixture/out" 2>&1; then exit 1; fi
[ -f "$fixture/home/agent-srv003/.ssh/authorized_keys" ]
[ -f "$fixture/etc/sudoers.d/agent-srv003" ]
grep -q '^failed ' "$fixture/state/agent-srv003-cleanup.status"
SUDO_USER=agent-srv003 SUDO_UID=1001 sh "$fixture/repo/cleanup-agent-access.sh" srv003 --self --confirm agent-srv003 > "$fixture/out"
worker=$(cat "$fixture/worker")
sh "$worker" srv003 agent-srv003 1001
[ ! -e "$fixture/account" ]
[ ! -e "$fixture/home/agent-srv003" ]
[ ! -e "$fixture/etc/sudoers.d/agent-srv003" ]
[ ! -e "$(dirname "$worker")" ]
grep -q '^success ' "$fixture/state/agent-srv003-cleanup.status"
[ -f "$fixture/revoked" ] && [ -f "$fixture/terminated" ]

prepare
touch "$fixture/busy"
SUDO_USER=agent-srv003 SUDO_UID=1001 sh "$fixture/repo/cleanup-agent-access.sh" srv003 --self --confirm agent-srv003 > "$fixture/out"
worker=$(cat "$fixture/worker")
if sh "$worker" srv003 agent-srv003 1001 > "$fixture/out" 2>&1; then exit 1; fi
grep -q '^failed ' "$fixture/state/agent-srv003-cleanup.status"
[ -f "$fixture/account" ]
[ ! -e "$fixture/etc/sudoers.d/agent-srv003" ]
[ ! -e "$fixture/home/agent-srv003/.ssh/authorized_keys" ]
[ ! -e "$(dirname "$worker")" ]
echo 'OK: Simulierter Selbst-Rückbau, Identitätsprüfung, Ergebnisprüfung und verbleibende Prozesse.'
