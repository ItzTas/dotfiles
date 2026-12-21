#!/usr/bin/env bash
# @use open_on copy_file

filename="screenshot_$(date '+%Y-%m-%d_%H-%M-%S-%3N').png"
path="$(xdg-user-dir PICTURES)/screenshots"
fullpath="$path/$filename"

mkdir -p "$path"

grim -g "$(slurp)" "$fullpath"

copy_file "sys_print" "$fullpath" "$fullpath"

open_on "sys_print" "$fullpath" "Screenshot saved" "Image saved in $fullpath" "$fullpath" "ocr"
