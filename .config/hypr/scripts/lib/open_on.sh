# shellcheck shell=bash
# @use open_path copy_text

open_on() {
	local app="$1"
	local icon="$2"
	local title="$3"
	local body="$4"
	local path="$5"
	local ocr="$6"

	local actions=(
		--action="default,open"
		--action="copy,copy"
	)
	[[ "$ocr" == "ocr" ]] && actions+=(--action="copy_text,copy text")

	local action
	action=$(dunstify -a "$app" -I "$icon" "${actions[@]}" "$title" "$body")

	case "$action" in
	"default" | "open")
		open_path "$path"
		;;
	"copy")
		setsid -f "$HOME/.local/bin/wl-copy-file" "$path"
		;;
	"copy_text")
		copy_text "$app" "$icon" "$path"
		;;
	esac
}
