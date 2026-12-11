#!/usr/bin/env bash
# PreToolUse hook (Bash): blocks plain `sudo`, which can't work here (no TTY for the password),
# and tells Claude which wrapper to use instead. Silent for every other command, so it costs no
# context unless it fires. The `Bash(sudo:*)` deny rule only sees commands that start with
# sudo; this also catches it after `;`, `&&`, `|`, `$(`, `xargs`, `env`, or as /usr/bin/sudo.

command=$(jq -r '.tool_input.command // ""')

# sudo in command position: at the start of a line or after a separator, optionally behind a
# path, a launcher or `NAME=value` assignments. `lsudo`/`ssudo` don't match, and neither does
# `sudo` as a plain argument (`grep sudo file`).
sudo_pattern='(^|[;&|({`]|\$\()[[:space:]]*((env|xargs|exec|nohup|time|command|[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*)[[:space:]]+)*([^[:space:]]*/)?sudo([[:space:]]|$)'
grep -qE "$sudo_pattern" <<<"$command" || exit 0

cat >&2 <<'EOF'
Plain `sudo` is blocked: there is no TTY for the password. Use the user's wrappers instead, which
open a graphical password prompt and redact secrets in the output:
  - this machine: lsudo [-s] COMMAND...      (options before COMMAND)
  - remote host:  ssudo [-s] HOST COMMAND... (HOST as given to ssh)
Add -s when the command has `;`, `|`, `&&`, redirections or loops, or only the first part runs as
root. Example: lsudo -s 'cat /etc/foo | grep bar > /root/out'. See `lsudo --help`.
EOF
exit 2
