#!/bin/sh
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
canonical="$ROOT/.opencode/skills/homelab-agent-access/SKILL.md"
loader="$ROOT/docs/opencode-global-skill.md"
for document in "$canonical" "$loader"; do
    [ "$(head -n 1 "$document")" = '---' ]
    grep -q '^name: homelab-agent-access$' "$document"
    grep -q '^description: .' "$document"
done
[ "$(CDPATH='' cd -- "$(dirname -- "$canonical")/../../.." && pwd)" = "$ROOT" ]
[ -f "$ROOT/README.md" ]
[ -f "$ROOT/setup-agent-access.sh" ]
[ -f "$ROOT/cleanup-agent-access.sh" ]
grep -q 'raw.githubusercontent.com/florianibach/homelab-agent-access/master/.opencode/skills/homelab-agent-access/SKILL.md' "$loader"
grep -q 'docs/opencode-global-skill.md' "$ROOT/README.md"
# Public workflow must not depend on the original owner's private environment.
if grep -Eq '/knowledge|/projects/|/root/|srv003|opencode-disk' "$canonical"; then
    echo 'Private installation details found in the shared workflow' >&2
    exit 1
fi
echo 'OK: Skill-Metadaten, Repository-Pfade, Loader-Verweis und portable Anleitung.'
