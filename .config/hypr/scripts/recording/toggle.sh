#!/usr/bin/env bash
# @use open_on

focused_monitor() {
	local monitors
	monitors=$(hyprctl monitors -j)

	local name
	name=$(jq -r 'first(.[] | select(.focused)) | .name // empty' <<<"$monitors")

	if [[ -z "$name" ]]; then
		name=$(jq -r '.[0].name // empty' <<<"$monitors")
	fi

	printf '%s' "$name"
}

record_gpu() {
	local capture="$1"
	local output="$2"

	gpu-screen-recorder -w "$capture" -c mp4 -f 60 -a "default_output|default_input" -ac aac -fallback-cpu-encoding yes -o "$output" && return 0

	[[ -s "$output" ]]
}

record() {
	local monitor="$1"
	local output="$2"

	record_gpu "$monitor" "$output" && return 0
	rm -f "$output"

	dunstify -a "sys_recording" -u critical "Recording through the portal" "Direct capture failed. Pick the screen to record in the portal dialog."
	record_gpu portal "$output"
}

if pidof -q gpu-screen-recorder; then
	killall -q -s INT gpu-screen-recorder
	exit 0
fi

if ! command -v gpu-screen-recorder >/dev/null 2>&1; then
	dunstify -a "sys_recording" "Error" "gpu-screen-recorder is not installed"
	exit 1
fi

monitor=$(focused_monitor)
if [[ -z "$monitor" ]]; then
	dunstify -a "sys_recording" "Error" "Could not detect the focused monitor"
	exit 1
fi

dir="$HOME/Videos/.recordings/system"
mkdir -p "$dir"

filename="$dir/recording_$(date '+%Y-%m-%d_%H-%M-%S').mp4"
basename=$(basename "$filename")

notify-send -a "sys_recording" "Recording Started" "Recording $monitor to $filename" || exit 1

if ! record "$monitor" "$filename"; then
	rm -f "$filename"
	dunstify -a "sys_recording" "Error" "Failed to record $monitor"
	exit 1
fi

tmpdir=$(mktemp -d)
thumbnail="$tmpdir/thumbnail.png"

if ! ffmpeg -y -i "$filename" -vframes 1 "$thumbnail"; then
	dunstify -a "sys_recording" "Error" "Failed to generate thumbnail"
	rm -rf "$tmpdir"
	exit 1
fi

open_on "sys_recording" "$thumbnail" "Recording Finished" "The recording has been saved as $basename" "$filename"

rm -rf "$tmpdir"
