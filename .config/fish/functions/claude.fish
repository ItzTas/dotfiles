function claude --wraps claude
    set -l parts (basename $PWD)
    if set -q TMUX_PANE
        set -a parts (tmux display-message -p -t $TMUX_PANE '#I')
    end
    set -a parts (date +%Hh%M)
    CLAUDE_REMOTE_CONTROL_SESSION_NAME_PREFIX=(string join - $parts) command claude $argv
end
