#!/usr/bin/with-contenv bashio
# shellcheck shell=bash
# One-shot setup: dirs, Claude Code install/update, settings, CLAUDE.md, memory, git, env file, MCP.

export CLAUDE_CONFIG_DIR=/data/claude
export HOME=/data/home
CONF=$CLAUDE_CONFIG_DIR
# /dev/shm is always a tmpfs in Supervisor containers (/run is not).
ENVFILE=/dev/shm/claude/env
OPTIONS=/data/options.json
BUILTIN_MD=/usr/share/ha-claude-code/instructions.md

mkdir -p "$CONF" "$HOME" /dev/shm/claude
chmod 700 "$CONF" /dev/shm/claude

# --- Working folder: HA config is mounted at $CLAUDE_WORKDIR (/homeassistant). Its name is the
# Remote Control environment name. /config is a symlink to it so the usual paths work. ---
WD=${CLAUDE_WORKDIR:-/homeassistant}
if [ "$WD" != /config ]; then
    if [ -L /config ] || [ ! -e /config ]; then ln -sfn "$WD" /config
    else bashio::log.warning "/config exists and is not a symlink; leaving it"; fi
fi

# --- Claude Code itself: not in the image; installed from Anthropic's signed apk repo and cached in /data ---
if bashio::config.true 'auto_update'; then mode=update; else mode=cached; fi
if ! command -v claude >/dev/null && [ ! -d /data/apk-cache ]; then
    bashio::log.info "First start: downloading Claude Code (about 170 MB)..."
else
    bashio::log.info "Installing Claude Code ($mode)..."
fi
if /usr/local/bin/claude-install "$mode"; then
    bashio::log.info "$(claude --version 2>&1 | head -1)"
else
    bashio::log.warning "Claude Code could not be installed (no internet?); the terminal keeps retrying"
fi

# --- settings.json: merge the permission mode (bypassPermissions is never set) and the secrets deny rules.
# Other settings and rules are kept. ---
PERM=$(bashio::config 'permission_mode')
SETTINGS=$CONF/settings.json
[ -s "$SETTINGS" ] || echo '{}' > "$SETTINGS"
tmp=$(mktemp)
PROTECT=false
bashio::config.true 'protect_secrets' && PROTECT=true
if jq --arg m "$PERM" --arg wd "/$WD" --argjson protect "$PROTECT" '
      [ ("Read", "Edit") as $tool | ("**/secrets.yaml", ".storage/**") as $path
        | "\($tool)(\($wd)/\($path))" ] as $managed
      | (.permissions //= {})
      | (if $m == "default" then del(.permissions.defaultMode) else .permissions.defaultMode = $m end)
      | .permissions.deny = ((.permissions.deny // []) - $managed + (if $protect then $managed else [] end))
      | (if .permissions.deny == [] then del(.permissions.deny) else . end)
    ' "$SETTINGS" > "$tmp"; then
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
    if [ -n "$rest" ]; then printf '%s\n' "$rest"; fi
} > "$MD.new"
mv "$MD.new" "$MD"

# --- Optional shared memory folder for this project ---
# Claude's project folder = cwd with non-alphanumerics replaced by "-".
PROJ=$CONF/projects/$(printf '%s' "$WD" | sed 's/[^A-Za-z0-9]/-/g')
if bashio::config.has_value 'memory_dir'; then
    MEM=$(bashio::config 'memory_dir')
    mkdir -p "$PROJ" "$MEM"
    # An empty folder Claude made itself can go; one with content is never replaced.
    if [ ! -L "$PROJ/memory" ]; then rmdir "$PROJ/memory" 2>/dev/null || true; fi
    if [ -L "$PROJ/memory" ] || [ ! -e "$PROJ/memory" ]; then
        ln -sfn "$MEM" "$PROJ/memory"
        bashio::log.info "Project memory -> $MEM"
    else
        bashio::log.warning "$PROJ/memory is a real folder; not replacing it with a link to $MEM"
    fi
elif [ -L "$PROJ/memory" ]; then
    rm "$PROJ/memory"
    bashio::log.info "memory_dir is empty: unlinked the project memory (the folder itself is kept)"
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
probe() {
    local code
    code=$(curl -s -o /dev/null -m 10 -w '%{http_code}' -H "Authorization: Bearer ${SUPERVISOR_TOKEN:-}" "$1") || code=unreachable
    echo "$code"
}
api=$(probe http://supervisor/core/api/)
case $api in
    200) bashio::log.info "Home Assistant API: 200" ;;
    *) bashio::log.warning "Home Assistant API: $api (is Home Assistant still starting?)" ;;
esac
mcp=$(probe http://supervisor/core/api/mcp)
case $mcp in
    404) bashio::log.warning "MCP endpoint not found (404): add the 'Model Context Protocol Server' integration in Home Assistant to give Claude HA tools" ;;
    401|403) bashio::log.warning "MCP endpoint refused the app's token ($mcp)" ;;
    unreachable|5*) bashio::log.warning "MCP endpoint: $mcp (is Home Assistant still starting?)" ;;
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
    # base64 keeps backslashes, tabs and newlines in values intact.
    while read -r name value; do
        [ -n "$name" ] || continue
        value=$(printf '%s' "$value" | base64 -d)
        if [[ $name =~ $PROTECTED ]]; then
            bashio::log.warning "env_vars: $name is reserved; skipped" >&2
            continue
        fi
        printf 'export %s=%q\n' "$name" "$value"
    done < <(jq -r '(.env_vars // [])[] | "\(.name) \(.value | tostring | @base64)"' "$OPTIONS")
} > "$ENVFILE"
umask 022
n=$(jq '(.env_vars // []) | length' "$OPTIONS")
if [ "$n" -gt 0 ]; then bashio::log.info "Read $n extra environment variable(s)"; fi

# --- Register the HA MCP server once ---
if command -v claude >/dev/null && ! /usr/local/bin/claude-register-mcp; then
    bashio::log.warning "Could not register the homeassistant MCP server"
fi

bashio::log.info "Setup done. Open the Web UI to log in or answer first-run prompts."
