# homelab-agent-access

Two small shell scripts to **grant and revoke temporary SSH access for an AI
agent** on a Linux server.
Designed for Debian, Ubuntu and Raspberry Pi OS, including ARM64. Requires
OpenSSH tools, `sudo`/`visudo`, `useradd`/`userdel` and `pgrep`, among other
standard system utilities. Interactive prompts are currently in German.

## Grant access

Copy or clone this repository onto the **target server**. The agent generates a
temporary key pair in its own environment and gives you a ready-to-paste command
containing the **public key as text**:

```sh
sudo sh setup-agent-access.sh srv003 'ssh-ed25519 REPLACE_WITH_PUBLIC_KEY_FROM_AGENT agent-comment'
```

The example contains a placeholder; use the complete command supplied by your
agent. No key file transfer or script editing is needed. The script creates
`/home/<username>/.ssh/authorized_keys` and writes the supplied public key there.
It does **not** generate the agent's private key on the target server or store a
key in this repository.

An existing `.pub` file path is still accepted as the second argument.
Without arguments, the script asks for the server name and public key text. It:

- creates a username such as `agent-srv003`, with the server name as its suffix;
- asks whether to grant full root privileges (default: **no**);
- aborts if the user, home directory or sudo rule already exists;
- configures key-based authentication with a locked password and no SSH
  forwarding or PTY allocation;
- displays the server's host key fingerprint for independent verification.

IPv4 addresses and URLs are also accepted. Dots are replaced, and a checksum is
appended to modified or long names to keep usernames within 32 characters.
IPv6 literals are not supported. Use **the same server name** when revoking
access. The server argument only determines the username: it **does not connect
to another server**.

**Root access means unrestricted, passwordless `sudo`.** Without root access,
the user receives no additional group or Docker privileges, but is **not in a
read-only sandbox**: they can modify their own files and use accessible services.
The script does not change the SSH service, firewall or Docker configuration.

## Revoke access

Close the agent's connections first. Run this on the target server as a
**different administrator**:

```sh
sudo sh cleanup-agent-access.sh srv003
```

After you confirm the exact username, the script removes the account, **its
entire home directory (including `authorized_keys`)** and its sudo rule. It
refuses to delete accounts it does not manage or accounts with running processes. The previously created manual
account `opencode-disk` is not managed by these scripts.

Private keys stay exclusively with the agent, **never in this repository**.
Remove the corresponding private key from the agent's environment after
revoking access. The companion OpenCode skill is installed separately in the
agent's global configuration.

## Tests

```sh
sh tests/test.sh
```

Tests cover username generation, syntax and safe aborts using simulated system
commands. They do not create or delete real users.
