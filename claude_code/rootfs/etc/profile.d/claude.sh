# shellcheck shell=sh
# Interactive shells in the add-on get the same environment as the loop.
# shellcheck disable=SC1091
[ -r /run/claude/env ] && . /run/claude/env
