# Claude Code for Home Assistant

A Home Assistant app (add-on) that runs [Claude Code](https://code.claude.com) on your HA host in
**Remote Control** mode. Start a session from the Claude app on your phone (or claude.ai/code) and Claude works
directly on your Home Assistant configuration: editing YAML, checking config, reading logs and using HA through
its MCP server.

- Downloads Claude Code from Anthropic's signed Alpine repository (stable channel) on first start, and keeps it updated.
- Web terminal in the HA sidebar for login and first-run prompts (ingress only, no open ports).
- Registers Home Assistant's MCP server automatically using the app's own token.
- Survives network drops: remote-control restarts with backoff and resumes sessions.
- Blocks Claude's file tools from `secrets.yaml` and `.storage` by default.
- Optional: your own CLAUDE.md, a versioned memory folder in `/config`, extra scripts on `PATH`, secret env vars.

## Install

[![Add repository to Home Assistant](https://my.home-assistant.io/badges/supervisor_add_addon_repository.svg)](https://my.home-assistant.io/redirect/supervisor_add_addon_repository/?repository_url=https%3A%2F%2Fgithub.com%2FSteveSaywell%2Fha-claude-code)

Or add it by hand: **Settings → Apps → App store → ⋮ → Repositories** and add
`https://github.com/SteveSaywell/ha-claude-code`. Then install **Claude Code** and follow its
[documentation](claude_code/DOCS.md).

You need Home Assistant 2026.12 or newer on Home Assistant OS or Supervised (apps aren't available on Container/Core installs), an
amd64 or aarch64 machine (e.g. Raspberry Pi 4/5, Home Assistant Green/Yellow, x86 mini PC), and a claude.ai
Pro, Max, Ultra, Team or Enterprise account.

## Security

The app has admin-level access to Home Assistant and write access to your configuration, and it's reachable
from anywhere you're signed in to the Claude app. Read the [security notes](claude_code/DOCS.md#security)
before you install it. To report a vulnerability, see [SECURITY.md](SECURITY.md).

The app is marked **experimental**: it works, but it's new and hasn't been tried on many setups yet.

## Not affiliated

This is a community project, not made or endorsed by Anthropic or the Home Assistant project.
Claude and Claude Code are trademarks of Anthropic.

## License

[MIT](LICENSE) for the code in this repository. Claude Code itself isn't part of it or of the published images:
the app downloads it from Anthropic, and [Anthropic's terms](https://code.claude.com/docs/en/legal-and-compliance)
apply to it.
