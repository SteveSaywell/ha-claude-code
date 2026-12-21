#!/usr/bin/with-contenv bashio
# shellcheck shell=bash
# One-shot setup: dirs, Claude Code update, settings, CLAUDE.md, memory, git, env file, MCP.

export CLAUDE_CONFIG_DIR=/data/claude
export HOME=/data/home
CONF=$CLAUDE_CONFIG_DIR
ENVFILE=/run/claude/env
OPTIONS=/data/options.json
BUILTIN_MD=/usr/share/ha-claude-code/instructions.md

mkdir -p "$CONF" "$HOME" /run/claude
chmod 700 "$CONF" /run/claude

# --- Working folder: HA config is mounted at $CLAUDE_WORKDIR (/homeassistant). Its name is the
# Remote Control environment name. /config is a symlink to it so the usual paths work. ---
WD=${CLAUDE_WORKDIR:-/homeassistant}
if [ "$WD" != /config ]; then
    if [ -L /config ] || [ ! -e /config ]; then ln -sfn "$WD" /config
    else bashio::log.warning "/config exists and is not a symlink; leaving it"; fi
fi

# --- Claude Code update (apk installs don't self-update) ---
if bashio::config.true 'auto_update'; then
    bashio::log.info "Checking for Claude Code updates..."
    if apk update >/dev/null 2>&1 && apk upgrade --no-cache claude-code >/dev/null 2>&1; then
        :
    else
        bashio::log.warning "apk upgrade claude-code failed; keeping the installed version"
    fi
fi
bashio::log.info "$(claude --version 2>&1 | head -1)"

# --- settings.json: merge the permission mode (bypassPermissions is never set) ---
PERM=$(bashio::config 'permission_mode')
SETTINGS=$CONF/settings.json
[ -s "$SETTINGS" ] || echo '{}' > "$SETTINGS"
tmp=$(mktemp)
if jq --arg m "$PERM" '
      if $m == "default"
      then (.permissions //= {}) | del(.permissions.defaultMode)
      else .permissions.defaultMode = $m end' "$SETTINGS" > "$tmp"; then
    mv "$tmp" "$SETTINGS"
else
    rm -f "$tmp"
    bashio::log.warning "$SETTINGS is not valid JSON; left unchanged"
fi

# --- User-level CLAUDE.md: a managed block of imports; anything outside it is kept ---
BEGIN='<!-- ha-claude-code:begin (managed by the app, edit outside this block) -->'
END='<!-- ha-claude-code:end -->'
MD=$CONF/CLAUDE.md
imports=()
bashio::config.true 'builtin_instructions' && imports+=("@$BUILTIN_MD")
if bashio::config.has_value 'claude_md'; then
    CMD=$(bashio::config 'claude_md')
    [ -f "$CMD" ] || bashio::log.warning "claude_md $CMD does not exist (yet); importing it anyway"
    imports+=("@$CMD")
fi
rest=""
[ -f "$MD" ] && rest=$(awk -v b="$BEGIN" -v e="$END" '$0==b{s=1;next} $0==e{s=0;next} !s' "$MD")
{
    if [ ${#imports[@]} -gt 0 ]; then
        printf '%s\n' "$BEGIN" "${imports[@]}" "$END"
    fi
    [ -n "$rest" ] && printf '%s\n' "$rest"
} > "$MD.new" && mv "$MD.new" "$MD"

# --- Optional shared memory folder for this project ---
if bashio::config.has_value 'memory_dir'; then
    MEM=$(bashio::config 'memory_dir')
    # Claude's project folder = cwd with non-alphanumerics replaced by "-".
    PROJ=$CONF/projects/$(printf '%s' "$WD" | sed 's/[^A-Za-z0-9]/-/g')
    mkdir -p "$PROJ" "$MEM"
    if [ -L "$PROJ/memory" ] || [ ! -e "$PROJ/memory" ]; then
        ln -sfn "$MEM" "$PROJ/memory"
        bashio::log.info "Project memory -> $MEM"
    else
        bashio::log.warning "$PROJ/memory is a real folder; not replacing it with a link to $MEM"
    fi
fi

# --- git ---
git config --global user.name "$(bashio::config 'git_user_name')"
git config --global user.email "$(bashio::config 'git_user_email')"
for d in /config "$WD"; do git config --global --get-all safe.directory 2>/dev/null | grep -qxF "$d" \
    || git config --global --add safe.directory "$d"; done

# --- PATH ---
BASE_PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
NEW_PATH=$BASE_PATH
if bashio::config.has_value 'extra_path'; then
    NEW_PATH="$(bashio::config 'extra_path'):$BASE_PATH"
fi

# --- Health checks (HTTP status only, never a token) ---
probe() { curl -s -o /dev/null -m 10 -w '%{http_code}' -H "Authorization: Bearer ${SUPERVISOR_TOKEN:-}" "$1" || echo ERR; }
bashio::log.info "Home Assistant API: $(probe http://supervisor/core/api/)"
mcp=$(probe http://supervisor/core/api/mcp)
case $mcp in
    404) bashio::log.warning "MCP endpoint not found (404): add the 'Model Context Protocol Server' integration in Home Assistant to give Claude HA tools" ;;
    401|403) bashio::log.warning "MCP endpoint refused the app's token ($mcp)" ;;
    *) bashio::log.info "MCP endpoint: $mcp" ;;
esac

# --- Env file for the tmux session and login shells (tmpfs, 0600) ---
PROTECTED='^(PATH|HOME|TZ|CLAUDE_CONFIG_DIR|CLAUDE_WORKDIR|SUPERVISOR_TOKEN|HA_URL|HA_TOKEN|HA_MCP_TOKEN|RC_SESSION_NAME|RC_PERMISSION_MODE|USE_BUILTIN_RIPGREP|CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC|DISABLE_NONESSENTIAL_TRAFFIC|CLAUDE_CODE_DISABLE_FEATURE_FLAGS)$'
umask 077
{
    printf 'export CLAUDE_CONFIG_DIR=%q\n' "$CONF"
    printf 'export HOME=%q\n' "$HOME"
    printf 'export PATH=%q\n' "$NEW_PATH"
    printf 'export USE_BUILTIN_RIPGREP=0\n'
    printf 'export TZ=%q\n' "${TZ:-UTC}"
    printf 'export CLAUDE_WORKDIR=%q\n' "$WD"
    printf 'export HA_URL=%q\n' "http://supervisor/core"
    printf 'export SUPERVISOR_TOKEN=%q\n' "${SUPERVISOR_TOKEN:-}"
    printf 'export HA_TOKEN=%q\n' "${SUPERVISOR_TOKEN:-}"
    printf 'export HA_MCP_TOKEN=%q\n' "${SUPERVISOR_TOKEN:-}"
    printf 'export RC_SESSION_NAME=%q\n' "$(bashio::config 'session_name')"
    printf 'export RC_PERMISSION_MODE=%q\n' "$PERM"
    while IFS=$'\t' read -r name value; do
        [ -n "$name" ] || continue
        if [[ $name =~ $PROTECTED ]]; then
            bashio::log.warning "env_vars: $name is reserved; skipped" >&2
            continue
        fi
        printf 'export %s=%q\n' "$name" "$value"
    done < <(jq -r '(.env_vars // [])[] | [.name, .value] | @tsv' "$OPTIONS")
} > "$ENVFILE"
umask 022
n=$(jq '(.env_vars // []) | length' "$OPTIONS")
[ "$n" -gt 0 ] && bashio::log.info "Exported $n extra environment variable(s)"

# --- Register the HA MCP server once (the header keeps a literal ${HA_MCP_TOKEN}) ---
# shellcheck disable=SC1090
. "$ENVFILE"
if ! timeout 60 claude mcp get homeassistant >/dev/null 2>&1; then
    # shellcheck disable=SC2016
    if timeout 60 claude mcp add --scope user --transport http homeassistant \
        http://supervisor/core/api/mcp \
        --header 'Authorization: Bearer ${HA_MCP_TOKEN}' >/dev/null 2>&1; then
        bashio::log.info "Registered MCP server 'homeassistant' (user scope)"
    else
        bashio::log.warning "Could not register the homeassistant MCP server"
    fi
fi

bashio::log.info "Setup done. Open the Web UI to log in or answer first-run prompts."
