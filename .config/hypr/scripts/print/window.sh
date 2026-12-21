#!/usr/bin/env bash
# @use open_on copy_file

filename="screenshot_$(date '+%Y-%m-%d_%H-%M-%S-%3N').png"
path="$(xdg-user-dir PICTURES)/screenshots"
fullpath="$path/$filename"

mkdir -p "$path"

hyprshot -m window -s -o "$path" -f "$filename"

max_retries=20
retry_interval=0.1
for ((i = 1; i <= max_retries; i++)); do
	if [ -f "$fullpath" ]; then
		sleep 0.6
		break
	fi
	sleep "$retry_interval"
done

copy_file "sys_print" "$fullpath" "$fullpath"

open_on "sys_print" "$fullpath" "Screenshot saved" "Image saved in $fullpath" "$fullpath" "ocr"
