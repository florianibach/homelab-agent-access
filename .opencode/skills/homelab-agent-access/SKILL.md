---
name: homelab-agent-access
description: Provision and revoke temporary SSH access for AI agents, with optional root privileges and controlled self-cleanup. Use for temporary agent accounts and homelab-agent-access workflows.
---

# Temporary SSH agent access

This is the canonical workflow. Follow the user's instructions and applicable
agent policies; possession of root privileges never authorizes unrelated changes.

## Locate and review the scripts

- When loaded from a local checkout, the repository root is three directories
  above this file (`../../../`). Read `README.md`, applicable `AGENTS.md` files,
  and the setup/cleanup scripts before using them.
- When loaded from GitHub, reading this document does not install the scripts.
  Establish a reviewed local checkout and a checkout on the target server with
  the user before running anything. Do not pipe fetched content into a shell.
- Confirm the actual target server/address and repository locations in both
  environments. Do not assume particular usernames, filesystem paths or hosts.
  The scripts' `SERVER` argument only determines the account suffix; it does
  not execute commands remotely. Retain that exact argument for cleanup.

## Provision access

1. Generate a separate temporary SSH key pair in the agent's persistent private
   storage, outside all repositories. Use restrictive permissions. Never
   overwrite/reuse existing keys or repurpose a GitHub key. Do not generate the
   private key on the target server. Keep secrets and private keys out of chat,
   Git, documentation and diagnostic output.
2. Explain root access and ask which level the user wants. Root means full
   passwordless sudo; without it, there are no additional sudo/Docker group
   privileges, but the account is not a read-only sandbox.
3. Provide one **ready-to-paste command containing the actual public key**:
   `sudo sh setup-agent-access.sh SERVER 'ssh-ed25519 ... comment'`.
   Replace every placeholder in the command given to the user. POSIX-shell-quote
   the entire key, including comments containing apostrophes or metacharacters.
   The user runs it inside the target server's checkout and answers the root
   prompt. Do not ask them to transfer a `.pub` file or edit the scripts. The
   setup script creates `.ssh/authorized_keys` with the supplied public key.
4. If the user/account/home/sudo rule already exists, stop and explicitly ask
   whether that exact account may be removed. Never overwrite it, automatically
   delete it, bypass ownership checks or silently choose another username.
   Establish its origin, active processes and home contents before removal.
   Never assume manually created accounts belong to these scripts.
5. Record the account name reported by setup; normalized/long server names use
   a checksum, so do not guess the name for cleanup. Obtain the target address
   and independently displayed SSH host-key fingerprint from the user. Verify
   the scanned host key against that fingerprint. Never blindly trust
   `ssh-keyscan` or disable strict host-key checking. Use a dedicated known-hosts
   file, explicit identity, `IdentitiesOnly=yes` and `BatchMode=yes`.

## Work within the approved scope

Inspect first, propose a plan and obtain approval for disruptive/destructive
changes. Verify results and document only sanitized findings. Root access does
not grant permission to delete application data, restart services or upgrade
software beyond the task. Keep the account while the user requests more work.

## Revoke access

1. Agree on cleanup with the user and explain that the **entire agent home**,
   including `authorized_keys`, will be deleted. Preserve required task results
   outside that home first. Do not remove unrelated accounts or application data.
2. With approval, a root-enabled agent on a systemd host may clean up its own
   script-managed account. From that account, run a fully specified command:
   `sudo -n sh cleanup-agent-access.sh SERVER --self --confirm EXACT_USERNAME`.
   The script validates `SUDO_USER`, `SUDO_UID` and ownership markers, copies a
   worker into root-only runtime storage and schedules an independent root job.
   This intentionally closes the agent's login sessions. Do not override its
   checks or force-delete/kill remaining processes if the worker reports failure.
3. Without root/systemd, close the agent's connections and provide a ready-to-paste
   command for another administrator: `sudo sh cleanup-agent-access.sh SERVER`.
   The administrator confirms the exact username. Existing active processes
   block this normal cleanup; do not terminate them without permission.
4. **Scheduled is not completed.** The self-cleanup worker checks account/home/
   sudo-rule removal and records `success` or `failed` in the root-only file
   `/var/lib/homelab-agent-access/EXACT_USERNAME-cleanup.status`. Provide the user
   with the exact `sudo cat ...` command. An SSH disconnect or failed reconnect
   alone does not prove account/home deletion. Without a second authorized
   connection, report that independent completion verification is still pending.
5. After confirmed cleanup, delete only the corresponding temporary private/
   public keys and host-key entry from the agent environment. Leave other keys
   and known-hosts entries untouched. Report account cleanup and local key
   deletion separately. If a worker fails, stop and explain the remaining state
   rather than claiming full cleanup.
