# shellcheck shell=sh
# Interactive shells in the app get the same environment as the loop.
# shellcheck disable=SC1091
[ -r /dev/shm/claude/env ] && . /dev/shm/claude/env
