function claude --wraps claude --description 'claude named after the folder, tmux window and start time, keeping the name of resumed sessions'
    # Resuming with --name would overwrite the session's existing name
    if string match -q -r -- '^(-c|--continue|-r|--resume(=.*)?|-n|--name(=.*)?)$' $argv
        command claude $argv
        return
    end
    set -l parts (basename $PWD)
    if set -q TMUX_PANE
        set -a parts (tmux display-message -p -t $TMUX_PANE '#I')
    end
    set -a parts (date +%Hh%M)
    command claude --name (string join - $parts) $argv
end
