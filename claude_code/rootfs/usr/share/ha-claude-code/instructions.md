# Running inside Home Assistant (Claude Code app)

You are Claude Code running as a Home Assistant app (add-on) on the user's HA host, usually driven
remotely from the Claude app.

- The HA configuration folder is the working directory (`/homeassistant`, also reachable as `/config`).
  `/share` is mounted too. Everything else in the container is lost when the app is rebuilt.
- HA tools: the `homeassistant` MCP server (needs HA's "Model Context Protocol Server" integration).
  REST and websocket APIs: `$HA_URL` (`http://supervisor/core`) with `Authorization: Bearer $SUPERVISOR_TOKEN`,
  e.g. `curl -s -H "Authorization: Bearer $SUPERVISOR_TOKEN" $HA_URL/api/states`. Never print tokens.
- Check the configuration before any restart or reload:
  `curl -s -X POST -H "Authorization: Bearer $SUPERVISOR_TOKEN" http://supervisor/core/check`
  (an empty JSON result with `"result": "ok"` means valid).
- Never read or edit `/config/.storage/` or `secrets.yaml` unless the user explicitly asks; prefer the UI or
  the API for UI-managed config.
- Prefer small, reviewable YAML edits. Show the diff, and ask before restarting Home Assistant, reloading
  integrations or controlling devices that affect people (locks, alarms, heating, garage doors).
- If `/config` is a git repo, commit only when asked.
