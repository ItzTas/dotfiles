#!/usr/bin/env bash

_find() {
	local selection
	selection=$(
		sesh list --icons | fzf-tmux -p 90%,70% \
			--no-sort --ansi --border-label ' sesh ' --prompt '⚡  ' \
			--header '  ^a all ^t tmux ^g configs ^x zoxide ^d kill ^f find ^y accept' \
			--bind 'tab:down,btab:up' \
			--bind 'ctrl-a:change-prompt(⚡  )+reload(sesh list --icons)' \
			--bind 'ctrl-t:change-prompt(🪟  )+reload(sesh list -t --icons)' \
			--bind 'ctrl-g:change-prompt(⚙️  )+reload(sesh list -c --icons)' \
			--bind 'ctrl-x:change-prompt(📁  )+reload(sesh list -z --icons)' \
			--bind 'ctrl-f:change-prompt(🔎  )+reload(bash ~/.config/sesh/scripts/tmux/fd_mixed.sh)' \
			--bind 'ctrl-d:execute(bash ~/.config/sesh/scripts/kill_safe.sh {2..})+change-prompt(⚡  )+reload(sesh list --icons)' \
			--bind 'shift-up:preview-up,shift-down:preview-down' \
			--bind 'ctrl-left:backward-word,ctrl-right:forward-word' \
			--bind 'ctrl-y:accept' \
			--preview-window 'right:50%' \
			--preview 'sesh preview {}'
	)

	[[ -z $selection ]] && return
	sesh connect "$selection"
}

_find
