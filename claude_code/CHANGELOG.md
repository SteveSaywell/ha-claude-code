# Changelog

## 0.3.0

**After updating:** the first start downloads Claude Code (about 170 MB) and needs internet access.
`protect_secrets` is on by default; turn it off if you want Claude to work in `secrets.yaml` or `.storage`.

- Fixed: on new installs the built-in instructions and `claude_md` were never loaded. If you installed 0.2.x, Claude
  has probably been running without them.
- Fixed: backslashes in `env_vars` values were doubled.
- Fixed: clearing `memory_dir` now unlinks the folder.
- Fixed: an unreachable Home Assistant API is logged as a warning.
- New option `protect_secrets`: blocks Claude's file tools from every `secrets.yaml` and from `.storage`.
- Claude Code is no longer inside the image. It's downloaded from Anthropic's signed repository on first start and
  cached in `/data` (left out of backups). With `auto_update` off, the downloaded version is kept.
- The session's tokens are now kept in memory only (`/dev/shm`). 0.2.x docs wrongly said that `/run` was.
- Corrected the security documentation: what the app can control, what runs without asking, where tokens and data go.
- Added a custom AppArmor profile, a minimum Home Assistant version (2026.12) and the `experimental` stage.
- Documented the Team/Enterprise Remote Control setting and how to uninstall.

## 0.2.1

- Moved the s6 user bundle to `/etc/s6-overlay/user-bundles.d` (fixes the s6-overlay deprecation warning at start).

## 0.2.0

- First public release.
- amd64 and aarch64, prebuilt images on GHCR.
- HA config mounted at `/homeassistant` (`/config` is a symlink).
- New options: `builtin_instructions`, `claude_md`, `memory_dir`, `extra_path`, `env_vars`.
- Removed `ha_token` and `ma_token` (the Supervisor token works for the API and MCP; use `env_vars` for others).
- Start log checks the MCP endpoint and says when the MCP Server integration is missing.

## 0.1.1

- remote-control runs with `--spawn same-dir`.

## 0.1.0

- First private build: Claude Code in Remote Control server mode inside tmux, ttyd web terminal via ingress.
