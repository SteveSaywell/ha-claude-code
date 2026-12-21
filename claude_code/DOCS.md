# Claude Code

Runs [Claude Code](https://code.claude.com) on your Home Assistant host in **Remote Control** mode, with your
HA configuration folder as its working directory. You drive it from the Claude app on your phone or from
claude.ai/code. A web terminal (sidebar / Open Web UI) shows the same session, for login and first-run prompts.

## Requirements

- A claude.ai **Pro, Max, Team or Enterprise** account. API keys, `claude setup-token` and
  `CLAUDE_CODE_OAUTH_TOKEN` can't be used with Remote Control.
- Recommended: Home Assistant's **Model Context Protocol Server** integration
  (Settings → Devices & services → Add integration). It gives Claude HA tools (states, services,
  history). Without it Claude can still use the REST API and edit YAML.

## First-time setup

1. Install the app. On the Info tab turn on **Show in sidebar**, then **Start** it.
2. Open the terminal (sidebar → Claude Code, or **Open Web UI**). It says Claude Code is not logged in:
   press Enter, open the URL it shows, sign in with your claude.ai account and paste the code back.
3. Answer `y` to **Enable Remote Control?** and to **Trust /homeassistant?**.
4. In the Claude app, open **Code**: the environment shows as **homeassistant · <hostname>**.
   Start a session there.

Login and settings live in `/data/claude`. They survive restarts and updates and are included in backups of
this app, so treat those backups as sensitive.

## The terminal

- Window 0 runs the remote-control loop. `Ctrl-b c` opens a shell in `/config`; `Ctrl-b 0` goes back.
- If remote-control exits (for example after about 10 minutes without network) it restarts with a backoff
  (5 s doubling to 5 min). Type `s` + Enter during the countdown for a shell.

## Options

| Option | Default | What it does |
|---|---|---|
| `session_name` | Home Assistant | Session name shown in the Claude app |
| `permission_mode` | default | `default` asks before edits and commands. `acceptEdits` applies file edits without asking (commands still ask). `plan` only plans. `bypassPermissions` is not offered |
| `auto_update` | true | Upgrades Claude Code (stable channel) on every start |
| `builtin_instructions` | true | Imports a short CLAUDE.md about working safely in HA ([source](https://github.com/SteveSaywell/ha-claude-code/blob/main/claude_code/rootfs/usr/share/ha-claude-code/instructions.md)) |
| `claude_md` | (empty) | Path of your own instructions to import, e.g. `/config/claude/CLAUDE.md` |
| `memory_dir` | (empty) | Folder for Claude's project memory, e.g. `/config/claude/memory` (otherwise it's hidden in `/data`) |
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
- Supervisor role `homeassistant`: Core endpoints only (check, logs, restart). It can't install, stop or
  reconfigure other apps.

## Start and stop from a dashboard

The app is `boot: manual`, so it only runs when you start it. Home Assistant creates a switch for it
(`switch.claude_code`, from the Supervisor integration). You can also use the action:

```yaml
action: hassio.app_start   # or hassio.app_stop / hassio.app_restart
data:
  app: <slug>_claude_code   # shown in the app's URL
```

## Security

- The app acts as a Home Assistant **administrator** and can write anything in your config. Anyone who can use
  the Claude app signed in to your account can reach it. Use a strong password and 2FA on your claude.ai account.
- Edits and commands follow `permission_mode`; commands always ask unless you approve them for the session.
- The web terminal is only reachable through HA ingress (admin users). nginx rejects anything but the ingress
  proxy, ttyd listens on loopback, and no ports are exposed.
- Tokens are written only to `/run/claude/env` (tmpfs, mode 600) and are never logged.
- Stop the app when you're not using it.

## Troubleshooting

- **Log** tab: the start log shows the Claude Code version, the API and MCP status codes, and setup warnings.
- **MCP endpoint not found (404)**: add the Model Context Protocol Server integration, then restart the app.
- **Sessions disconnect / "not logged in"**: the login expired. Open the terminal and log in again.
- Anything installed by hand inside the container (`apk add …`) is lost when the app updates.
