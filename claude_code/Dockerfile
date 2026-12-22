# Multi-arch Alpine 3.24 base with s6-overlay v3 + bashio. Alpine 3.24 ships Node.js 24
# (global WebSocket, handy for scripts that talk to the HA websocket API).
ARG BUILD_FROM=ghcr.io/home-assistant/base:3.24
FROM ${BUILD_FROM}
SHELL ["/bin/ash", "-o", "pipefail", "-c"]

ARG BUILD_ARCH
ARG BUILD_VERSION
# Claude Code is NOT in this image (it's Anthropic's, not MIT): claude-install downloads it on the user's
# machine from Anthropic's signed apk repo. This is that repo's signing key (sha256 from code.claude.com/docs/en/setup).
ARG CLAUDE_KEY_SHA256=395759c1f7449ef4cdef305a42e820f3c766d6090d142634ebdb049f113168b6

RUN apk add --no-cache \
        bash curl git tmux ttyd nginx sqlite jq ripgrep openssh-client \
        nodejs nano ca-certificates tzdata libgcc libstdc++ \
    && curl -fsSL -o /etc/apk/keys/claude-code.rsa.pub \
        https://downloads.claude.ai/keys/claude-code.rsa.pub \
    && echo "${CLAUDE_KEY_SHA256}  /etc/apk/keys/claude-code.rsa.pub" | sha256sum -c - \
    && echo "https://downloads.claude.ai/claude-code/apk/stable" >> /etc/apk/repositories

ENV CLAUDE_CONFIG_DIR=/data/claude \
    HOME=/data/home \
    USE_BUILTIN_RIPGREP=0 \
    CLAUDE_WORKDIR=/homeassistant

COPY rootfs /
RUN chmod +x /etc/s6-overlay/scripts/*.sh /usr/local/bin/* /etc/s6-overlay/s6-rc.d/*/run

LABEL \
    io.hass.name="Claude Code" \
    io.hass.description="Claude Code in Remote Control mode for Home Assistant" \
    io.hass.type="addon" \
    io.hass.arch="${BUILD_ARCH}" \
    io.hass.version="${BUILD_VERSION}" \
    org.opencontainers.image.title="Claude Code for Home Assistant" \
    org.opencontainers.image.source="https://github.com/SteveSaywell/ha-claude-code" \
    org.opencontainers.image.licenses="MIT"
