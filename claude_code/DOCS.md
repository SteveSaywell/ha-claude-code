# Claude Code

Runs [Claude Code](https://code.claude.com) on your Home Assistant host in **Remote Control** mode, with your
HA configuration folder as its working directory. You drive it from the Claude app on your phone or from
claude.ai/code. A web terminal (sidebar / Open Web UI) shows the same session, for login and first-run prompts.

This is a community project, not made or endorsed by Anthropic or the Home Assistant project. Claude Code itself is
downloaded from Anthropic when the app first starts, and
[Anthropic's terms](https://code.claude.com/docs/en/legal-and-compliance) apply to it.

## Requirements

- Home Assistant 2026.12 or newer, and about 600 MB of free disk space.
- A claude.ai **Pro, Max, Ultra, Team or Enterprise** account. API keys, `claude setup-token` and
  `CLAUDE_CODE_OAUTH_TOKEN` can't be used with Remote Control.
  On Team and Enterprise an Owner must first turn on **Remote Control** in the
  [Claude Code admin settings](https://claude.ai/admin-settings/claude-code).
- Recommended: Home Assistant's **Model Context Protocol Server** integration
  (Settings → Devices & services → Add integration). It gives Claude HA tools (states, services,
  history). Without it Claude can still use the REST API and edit YAML.

## First-time setup

1. Install the app. On the Info tab turn on **Show in sidebar**, then **Start** it.
   The first start downloads Claude Code (about 170 MB), so give it a few minutes; the **Log** tab shows progress.
2. Open the terminal (sidebar → Claude Code, or **Open Web UI**). It says Claude Code is not logged in:
   press Enter, open the URL it shows, sign in with your claude.ai account and paste the code back.
3. Answer `y` to **Enable Remote Control?** and to **Trust /homeassistant?**.
4. In the Claude app, open **Code**: the environment shows as **homeassistant · <hostname>**.
   Start a session there.

Login and settings live in `/data/claude`. They survive restarts and updates and are included in backups of
this app, so treat those backups as sensitive. The downloaded package is cached in `/data/apk-cache`, which is
left out of backups.

## The terminal

- Window 0 runs the remote-control loop. `Ctrl-b c` opens a shell in `/config`; `Ctrl-b 0` goes back.
- If remote-control exits (for example after about 10 minutes without network) it restarts with a backoff
  (5 s doubling to 5 min). Type `s` + Enter during the countdown for a shell.

## Options

| Option | Default | What it does |
|---|---|---|
| `session_name` | Home Assistant | Session name shown in the Claude app |
| `permission_mode` | default | `default` asks before edits and before commands that change things. `acceptEdits` also edits, moves and deletes files in your config without asking. `plan` only plans. `bypassPermissions` is not offered. See [Security](#security) |
| `protect_secrets` | true | Blocks Claude's file tools from every `secrets.yaml` and from `.storage`. See [Security](#security) for its limits |
| `auto_update` | true | Upgrades Claude Code (stable channel) on every start. When off, the downloaded version is kept |
| `builtin_instructions` | true | Imports a short CLAUDE.md about working safely in HA ([source](https://github.com/SteveSaywell/ha-claude-code/blob/main/claude_code/rootfs/usr/share/ha-claude-code/instructions.md)) |
| `claude_md` | (empty) | Path of your own instructions to import, e.g. `/config/claude/CLAUDE.md` |
| `memory_dir` | (empty) | Folder for Claude's project memory, e.g. `/config/claude/memory` (otherwise it's hidden in `/data`). Clearing it unlinks the folder but doesn't delete it |
| `extra_path` | (empty) | Folders put in front of `PATH`, e.g. `/config/claude/bin` for your own scripts |
| `git_user_name` / `git_user_email` | Claude Code (Home Assistant) | Commit identity, if `/config` is a git repo |
| `env_vars` | (none) | Extra variables (name + secret value) for your scripts, e.g. API tokens |

`/data/claude/CLAUDE.md` is your user-level CLAUDE.md. The app manages only the block between its
`ha-claude-code` markers; add anything else outside it from the terminal.

## What Claude gets

- `/homeassistant` = your config (read-write; `/config` links to it) and `/share`.
- Tools: git, sqlite3, jq, ripgrep, tmux, nano, curl, ssh client, Node.js 24.
- MCP server `homeassistant` → `http://supervisor/core/api/mcp`, authenticated with the app's Supervisor token.
- Environment: `HA_URL=http://supervisor/core` and `SUPERVISOR_TOKEN` (also as `HA_TOKEN`), for the REST and
  websocket APIs. Config check: `curl -X POST -H "Authorization: Bearer $SUPERVISOR_TOKEN" http://supervisor/core/check`.
- Supervisor role `homeassistant`: directly, only the Core endpoints (check, logs, restart). Through Home Assistant's
  own API it can do much more; see [Security](#security).

## Start and stop from a dashboard

The app is `boot: manual`, so it only runs when you start it. Home Assistant creates a switch for it
(`switch.claude_code`, from the Supervisor integration). You can also use the action:

```yaml
action: hassio.app_start   # or hassio.app_stop / hassio.app_restart
data:
  app: <slug>_claude_code   # shown in the app's URL
```

## Security

**What it can do**

- The app acts as a Home Assistant **administrator** and can write anything in your config. Through Home Assistant's
  API an administrator can also control every device, start, stop, install and reconfigure other apps, make backups
  and reboot the host.
- Anyone who can use the Claude app signed in to your account can reach it. Use a strong password and 2FA on your
  claude.ai account, and consider turning on
  [trusted devices](https://code.claude.com/docs/en/remote-control) for Remote Control.
- Stop the app when you're not using it.

**What it asks before doing** ([details](https://code.claude.com/docs/en/permission-modes))

- Reading files in your config and read-only commands (`ls`, `cat`, `grep`, …) never ask.
- `default`: edits and all other commands ask, unless you approved them earlier or allowed them in your settings.
- `acceptEdits`: file edits and `mkdir`, `touch`, `rm`, `rmdir`, `mv`, `cp` and `sed` inside your config run without
  asking. Keep your config in git, or have backups, before you use it.

**Your data**

- What Claude reads (config files, logs, states) is sent to Anthropic to be processed, like anything you type to
  Claude. See [Claude Code data usage](https://code.claude.com/docs/en/data-usage).
- `protect_secrets` adds deny rules for every `secrets.yaml` and for `.storage`. They cover Claude's file tools and
  common commands such as `cat`, but not every route: a recursive `grep` or a script could still read those files. It's
  a guard rail, not a sandbox. Other files can hold secrets too, such as `zigbee2mqtt/configuration.yaml`; add your
  own rules to `/data/claude/settings.json`, and the app keeps them.

**Where tokens are kept**

- The session's environment, with the app's token and your `env_vars`, is written to `/dev/shm/claude/env` (memory
  only, readable only by root) and never logged. Claude and the commands it runs can read those variables.
- `env_vars` are also stored in the app's options (`/data/options.json`), as for any app, and so in its backups.
- Your claude.ai login is stored in `/data/claude`.

**The web terminal** is only reachable through HA ingress (admin users). nginx rejects anything but the ingress
proxy, ttyd listens on loopback, and no ports are exposed.

## Troubleshooting

- **Log** tab: the start log shows the Claude Code version, the API and MCP status codes, and setup warnings.
- **MCP endpoint not found (404)**: add the Model Context Protocol Server integration, then restart the app.
- **Sessions disconnect / "not logged in"**: the login expired. Open the terminal and log in again.
- Anything installed by hand inside the container (`apk add …`) is lost when the app updates.
- **Claude Code could not be installed**: the first start needs internet access to `downloads.claude.ai`. The terminal
  keeps retrying; later starts can use the cached copy.
- **Claude can't read `secrets.yaml` or `.storage`**: that's `protect_secrets`. Turn it off and restart the app if you
  need it.
- **"Remote Control is disabled by your organization"**: an Owner has to turn it on (see Requirements).

## Uninstall

1. In the terminal press `Ctrl-b c` and run `claude auth logout`, so the login is no longer valid.
2. Uninstall the app and choose to remove its data. That deletes the login, settings and cached package.
3. Files in your config are kept, including anything Claude changed and your `memory_dir` folder. Delete old backups of
   this app if you don't want to keep a copy of its data.
