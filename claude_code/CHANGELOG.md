# Changelog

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
