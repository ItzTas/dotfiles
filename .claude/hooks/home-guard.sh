#!/usr/bin/env bash
# PreToolUse hook (Write, NotebookEdit, Playwright MCP): blocks creating a new, visible file
# directly in $HOME, where loose files pile up when Claude runs from ~ on an unrelated task.
# Editing a file that already exists there and dotfiles (~/.zshrc) still go through. Silent
# unless it fires. Bash redirections aren't covered; the CLAUDE.md rule handles those.

input=$(cat)
path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // .tool_input.filename // ""' <<<"$input")
[[ -n $path ]] || exit 0

# Playwright resolves a relative `filename` against the workspace root, i.e. the session's cwd.
if [[ $path != /* ]]; then
	cwd=$(jq -r '.cwd // ""' <<<"$input")
	path="${cwd:-$PWD}/$path"
fi
path=$(realpath -ms -- "$path")

[[ $(dirname -- "$path") == "$HOME" ]] || exit 0
[[ $(basename -- "$path") == .* ]] && exit 0
[[ -e $path ]] && exit 0

cat >&2 <<EOF
Blocked: $path would be a new loose file directly in the user's home. Put it where it belongs
(see "Where new files go" in ~/.claude/CLAUDE.md):
  - throwaway (snapshots, logs, test output, one-off helpers): the session scratchpad
  - script, small tool or setup the user will run again: ~/Scripts/ (several files: ~/Scripts/<name>/)
  - note, plan, draft, report: ~/Docs/
  - new code project: ~/Workspace/github.com/ItzTas/personal-projects/<name>/
  - file downloaded for the user to keep: ~/Downloads/
For a Playwright filename, use an absolute path in its output dir: $HOME/.cache/playwright-mcp/<name>.
EOF
exit 2
