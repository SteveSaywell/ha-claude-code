#!/bin/bash
# Starts the built image like the Supervisor does (fake Supervisor API, ingress address, AppArmor profile) and checks
# a fresh install, then offline starts with changed options.
#   tests/smoke.sh IMAGE      needs Docker, and sudo for AppArmor (skipped where AppArmor isn't available)
# Single-quoted commands are expanded inside the container.
# shellcheck disable=SC2016
set -euo pipefail
IMAGE=$1
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=$(mktemp -d)
NET=ha-smoke APP=ha-smoke-app SUP=ha-smoke-supervisor
SECOPT=()
fails=0

# Invoked by the trap.
# shellcheck disable=SC2329
cleanup() {
    docker rm -f "$APP" "$SUP" >/dev/null 2>&1 || true
    docker network rm "$NET" >/dev/null 2>&1 || true
}
trap cleanup EXIT

check() {  # check "description" command...
    local what=$1; shift
    if "$@" >/dev/null 2>&1; then echo "ok    $what"; else echo "FAIL  $what"; fails=$((fails + 1)); fi
}
app() { docker exec "$APP" bash -lc "$1"; }
absent() { ! app "$1"; }
logged() { docker logs "$APP" 2>&1 | grep -F "$1"; }
# Status code of the web terminal as seen from another container.
web() { docker run --rm --network "$NET" python:3-alpine python -c "
import urllib.request, urllib.error
try: print(urllib.request.urlopen('http://$APP:8099/', timeout=10).status)
except urllib.error.HTTPError as err: print(err.code)"; }

options() {  # options PROTECT MEMORY_DIR AUTO_UPDATE
    jq -n --argjson protect "$1" --arg mem "$2" --argjson update "$3" '{
        session_name: "Smoke test", permission_mode: "acceptEdits", protect_secrets: $protect, auto_update: $update,
        builtin_instructions: true, git_user_name: "Smoke", git_user_email: "smoke@example.com",
        env_vars: [{name: "TRICKY", value: "a\\b\tc $d '\''e'\''"}, {name: "PATH", value: "/nope"}]
    } + (if $mem == "" then {} else {memory_dir: $mem} end)' | docker exec -i "$SUP" sh -c 'cat > /data/options.json'
}
start() {  # start [extra docker args]; the container is recreated each time, as on Home Assistant
    docker rm -f "$APP" >/dev/null 2>&1 || true
    docker run -d --name "$APP" --network "$NET" -e SUPERVISOR_TOKEN=smoke-token -e TZ=Europe/London \
        --tmpfs /dev/shm ${SECOPT[@]+"${SECOPT[@]}"} \
        -v "$WORK/data:/data" -v "$WORK/config:/homeassistant" -v "$WORK/share:/share" "$@" "$IMAGE" >/dev/null
    for _ in $(seq 180); do
        if logged "Setup done" >/dev/null; then sleep 5; return; fi
        if [ "$(docker inspect -f '{{.State.Running}}' "$APP")" != true ]; then break; fi
        sleep 2
    done
    echo "FAIL  app did not finish its setup"; docker logs "$APP"; exit 1
}

mkdir -p "$WORK"/{data,config,share}
echo 'default_config:' > "$WORK/config/configuration.yaml"
if [ "$(cat /sys/module/apparmor/parameters/enabled 2>/dev/null)" = Y ]; then
    sudo apparmor_parser -r -W "$HERE/../claude_code/apparmor.txt"
    SECOPT=(--security-opt apparmor=claude_code)
else
    echo "skip  AppArmor is not available here"
fi
docker network create --subnet 172.30.32.0/23 "$NET" >/dev/null
docker run -d --name "$SUP" --network "$NET" --ip 172.30.32.2 --network-alias supervisor \
    -v "$WORK/data:/data" -v "$HERE/supervisor_stub.py:/stub.py:ro" python:3-alpine python /stub.py >/dev/null

if docker run --rm --entrypoint sh "$IMAGE" -c 'command -v claude' >/dev/null; then
    echo "FAIL  Claude Code is inside the image"; fails=$((fails + 1))
fi

echo "== Fresh install"
options true /config/memory true
start
docker logs "$APP" 2>&1 | grep -E 'INFO|WARN|ERR' || true
check "Claude Code installed" app 'claude --version'
check "built-in instructions imported" app 'grep -qxF "@/usr/share/ha-claude-code/instructions.md" /data/claude/CLAUDE.md'
check "secrets deny rules" app 'jq -e ".permissions.deny | index(\"Read(//homeassistant/**/secrets.yaml)\") and index(\"Edit(//homeassistant/.storage/**)\")" /data/claude/settings.json'
check "permission mode" app 'jq -e ".permissions.defaultMode == \"acceptEdits\"" /data/claude/settings.json'
check "env_vars value intact" app '[ "$TRICKY" = "$(jq -r ".env_vars[0].value" /data/options.json)" ]'
check "reserved env_vars skipped" app '[ "$PATH" != /nope ]'
check "env file private and in memory" app '[ "$(stat -c %a /dev/shm/claude/env)" = 600 ] && df /dev/shm | grep -q "^tmpfs\|^shm"'
check "memory folder linked" app '[ "$(readlink /data/claude/projects/-homeassistant/memory)" = /config/memory ]'
check "MCP server registered" app 'claude mcp get homeassistant'
check "MCP token not on disk" absent 'grep -rq smoke-token /data/claude'
check "API and MCP reachable" logged "MCP endpoint: 405"
check "session running" app 'tmux has-session -t claude'
check "login prompt shown" app 'tmux capture-pane -p -t claude | grep -q "not logged in"'
check "terminal open to ingress" test "$(docker exec "$SUP" python -c "import urllib.request; print(urllib.request.urlopen('http://$APP:8099/', timeout=10).status)")" = 200
check "terminal closed to others" test "$(web)" = 403
check "apk and git work" app 'cd /config && git init -q . && git status && apk info claude-code'

echo "== Second start: offline, options changed"
echo '# mine' | docker exec -i "$APP" sh -c 'cat >> /data/claude/CLAUDE.md'
options false "" true
start --add-host downloads.claude.ai:127.0.0.1 --add-host dl-cdn.alpinelinux.org:127.0.0.1
check "Claude Code installed from cache" app 'claude --version'
check "own CLAUDE.md text kept" app 'grep -qxF "# mine" /data/claude/CLAUDE.md'
check "imports not duplicated" app '[ "$(grep -c instructions.md /data/claude/CLAUDE.md)" = 1 ]'
check "deny rules removed" app 'jq -e ".permissions | has(\"deny\") | not" /data/claude/settings.json'
check "memory folder unlinked, contents kept" app '[ ! -e /data/claude/projects/-homeassistant/memory ] && [ -d /config/memory ]'

echo "== Third start: offline, auto_update off"
options true "" false
start --add-host downloads.claude.ai:127.0.0.1 --add-host dl-cdn.alpinelinux.org:127.0.0.1
check "Claude Code installed from cache" app 'claude --version'

if [ "$fails" -gt 0 ]; then echo "$fails check(s) failed"; docker logs "$APP" 2>&1 | tail -50; exit 1; fi
echo "All checks passed"
