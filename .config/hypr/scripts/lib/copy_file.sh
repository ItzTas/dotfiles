# shellcheck shell=bash

copy_file() {
	local app="$1"
	local icon="$2"
	local path="$3"

	local bin="$HOME/.local/bin/wl-copy-file"
	if [[ ! -x "$bin" ]]; then
		dunstify -a "$app" -I "$icon" -u low "Building wl-copy-file" "Only on the first copy, takes about 30 seconds"
		if ! "$HOME/.cargo/bin/cargo" install --path "$HOME/.config/hypr/tools/wl-copy-file" --root "$HOME/.local" >/dev/null 2>&1; then
			dunstify -a "$app" -I "$icon" -u critical "Copy failed" "Could not build wl-copy-file"
			return 1
		fi
	fi

	setsid -f "$bin" "$path"
}
