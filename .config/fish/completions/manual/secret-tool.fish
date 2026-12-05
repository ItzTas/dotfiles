set -l cmds store lookup clear search lock

complete -c secret-tool -f
complete -c secret-tool -n "not __fish_seen_subcommand_from $cmds" -a store -d 'Store a secret'
complete -c secret-tool -n "not __fish_seen_subcommand_from $cmds" -a lookup -d 'Look up a secret'
complete -c secret-tool -n "not __fish_seen_subcommand_from $cmds" -a clear -d 'Remove matching secrets'
complete -c secret-tool -n "not __fish_seen_subcommand_from $cmds" -a search -d 'Search matching items'
complete -c secret-tool -n "not __fish_seen_subcommand_from $cmds" -a lock -d 'Lock a collection'

complete -c secret-tool -n '__fish_seen_subcommand_from store lock' -l collection -x -d 'Collection'
complete -c secret-tool -n '__fish_seen_subcommand_from store' -l label -x -d 'Item label'
complete -c secret-tool -n '__fish_seen_subcommand_from search' -l all -d 'Return all results'
complete -c secret-tool -n '__fish_seen_subcommand_from search' -l unlock -d 'Unlock items'
