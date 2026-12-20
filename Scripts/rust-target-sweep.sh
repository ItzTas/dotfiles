#!/usr/bin/env bash
# Deletes every cargo build directory found under the search roots.
# A build dir is recognized by the CACHEDIR.TAG that cargo writes at its root,
# so custom names (CARGO_TARGET_DIR), hidden folders and worktrees are covered
# and cargo's internal layout doesn't matter.
# Usage: rust-target-sweep.sh [--dry-run]
set -euo pipefail

roots=("$HOME" /var/tmp)
# A build dir touched this recently is skipped: a cargo build may be running in it.
busy_minutes=30

dry_run=false
[[ ${1:-} == --dry-run ]] && dry_run=true

# find exits non-zero on unreadable folders; process substitution ignores that.
while IFS= read -r -d '' tag; do
	grep -qs 'created by cargo' "$tag" || continue
	dir=${tag%/CACHEDIR.TAG}
	# find lists a build dir before its nested ones (e.g. target/<triple>).
	[[ -n ${last:-} && $dir == "$last"/* ]] && continue
	last=$dir
	if [[ -n $(find "$dir" -type f -mmin "-$busy_minutes" -print -quit 2>/dev/null) ]]; then
		echo "skip (modified in the last ${busy_minutes}min): $dir"
		continue
	fi
	echo "remove $(du -sh "$dir" | cut -f1): $dir"
	"$dry_run" || rm -rf -- "$dir"
done < <(
	find "${roots[@]}" -xdev \
		\( -path "$HOME/.local/share/Trash" -o -path "$HOME/.local/share/Steam" \
		-o -path "${CARGO_HOME:-$HOME/.cargo}" \) -prune \
		-o -name CACHEDIR.TAG -type f -print0 2>/dev/null
)
