#!/bin/sh
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
. "$ROOT/lib/common.sh"
for file in "$ROOT"/*.sh "$ROOT"/lib/*.sh "$ROOT"/tests/*.sh; do sh -n "$file"; done
set_identity srv003
[ "$username" = agent-srv003 ]
set_identity 192.168.2.13
[ "${#username}" -le 32 ]
set_identity srv003
set_identity https://SRV003:22/path
[ "$username" = agent-srv003 ]
set_identity srv003.example.org
[ "${#username}" -le 32 ]
first=$username
set_identity srv003-example-org
[ "$first" != "$username" ]
set_identity a-very-long-hostname-with-more-than-thirty-two-characters
[ "${#username}" -le 32 ]
if (set_identity '../root') 2>/dev/null; then echo 'Unsafe input accepted' >&2; exit 1; fi

temp=$(mktemp -d)
trap 'rm -rf -- "$temp"' 0
ssh-keygen -q -t ed25519 -N '' -C "agent's test key" -f "$temp/key"
expected_key=$(cat "$temp/key.pub")
set_public_key "$expected_key"
[ "$key" = "$expected_key" ]
set_public_key "$temp/key.pub"
[ "$key" = "$expected_key" ]
if (set_public_key 'ssh-ed25519 invalid') 2>/dev/null; then exit 1; fi
if (set_public_key "restrict $expected_key") 2>/dev/null; then exit 1; fi
if (set_public_key "$expected_key
$expected_key") 2>/dev/null; then exit 1; fi
if (set_public_key "$temp/key") 2>/dev/null; then exit 1; fi
mkdir "$temp/bin"
cat > "$temp/bin/id" <<'EOF'
#!/bin/sh
echo 0
EOF
cat > "$temp/bin/getent" <<'EOF'
#!/bin/sh
echo 'agent-srv003:x:1001:1001:unmanaged:/home/agent-srv003:/bin/sh'
EOF
for name in useradd userdel install ssh-keygen visudo pgrep; do
    cat > "$temp/bin/$name" <<'EOF'
#!/bin/sh
echo 'UNEXPECTED_MUTATION_OR_COMMAND' >&2
exit 99
EOF
done
chmod +x "$temp/bin/"*
if PATH="$temp/bin:$PATH" sh "$ROOT/setup-agent-access.sh" srv003 > "$temp/out" 2>&1; then
    echo 'Existing account was accepted' >&2; exit 1
fi
grep -q 'existiert bereits' "$temp/out"
if PATH="$temp/bin:$PATH" sh "$ROOT/cleanup-agent-access.sh" srv003 > "$temp/out" 2>&1; then
    echo 'Unmanaged account was accepted' >&2; exit 1
fi
grep -q 'Kein passendes' "$temp/out"
if grep -q UNEXPECTED_MUTATION_OR_COMMAND "$temp/out"; then exit 1; fi
cat > "$temp/bin/getent" <<'EOF'
#!/bin/sh
echo 'agent-srv003:x:1001:1001:homelab-agent-access/srv003:/home/agent-srv003:/bin/sh'
EOF
cat > "$temp/bin/pgrep" <<'EOF'
#!/bin/sh
exit 0
EOF
if PATH="$temp/bin:$PATH" sh "$ROOT/cleanup-agent-access.sh" srv003 > "$temp/out" 2>&1; then
    echo 'Active account was accepted' >&2; exit 1
fi
grep -q 'aktive Prozesse' "$temp/out"
cat > "$temp/bin/pgrep" <<'EOF'
#!/bin/sh
exit 1
EOF
if printf 'nein\n' | PATH="$temp/bin:$PATH" sh "$ROOT/cleanup-agent-access.sh" srv003 > "$temp/out" 2>&1; then
    echo 'Unconfirmed deletion was accepted' >&2; exit 1
fi
grep -q 'Bestätigung stimmt nicht' "$temp/out"
if grep -q UNEXPECTED_MUTATION_OR_COMMAND "$temp/out"; then exit 1; fi
echo 'OK: Syntax, Namen, Schlüsseltext/Datei, ungültige Schlüssel, Kontoschutz und Löschbestätigung.'
sh "$ROOT/tests/self-cleanup-test.sh"
sh "$ROOT/tests/skill-test.sh"
