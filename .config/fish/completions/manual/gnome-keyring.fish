set -l cmds certificate-exception import version

complete -c gnome-keyring -f
complete -c gnome-keyring -n "not __fish_seen_subcommand_from $cmds" -a certificate-exception -d 'Manage certificate exceptions'
complete -c gnome-keyring -n "not __fish_seen_subcommand_from $cmds" -a import -d 'Import keys/certificates'
complete -c gnome-keyring -n "not __fish_seen_subcommand_from $cmds" -a version -d 'Show version'
complete -c gnome-keyring -n '__fish_seen_subcommand_from import' -F
