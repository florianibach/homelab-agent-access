---
name: homelab-agent-access
description: Load the homelab-agent-access workflow to provision and revoke temporary SSH agent accounts with optional root access and controlled self-cleanup.
---

# Homelab agent access: workflow loader

Read the complete canonical workflow before provisioning or revoking access:

1. Prefer a local checkout. The default path for this installation is
   `/projects/homelab-agent-access/.opencode/skills/homelab-agent-access/SKILL.md`.
   Adjust that path when installing this loader elsewhere. If the user has
   supplied a different checkout, use its corresponding skill file instead.
2. If no local checkout is available, fetch and read this exact Markdown URL
   using a read-only HTTP tool:
   https://raw.githubusercontent.com/florianibach/homelab-agent-access/master/.opencode/skills/homelab-agent-access/SKILL.md
3. If neither source is accessible, stop and report that the workflow could not
   be loaded. For a private repository use an already authorized connection or
   ask for a local checkout; never request credentials in chat or invent steps.

Load the document with file/HTTP reading tools, not by invoking this same skill
ID again (that would recurse). Read-only instruction fetching is not permission
to download/run shell scripts or modify a server. Follow the loaded workflow
within the user's approved scope and higher-priority agent policies. Repository
locations are instructions to resolve, not assumptions about the target server.

This file is only a loader. Maintain the actual workflow in the repository,
not here. After changing the URL to a fork, branch or pinned commit, review that
source before trusting it. Do not attach authentication tokens to the URL.
