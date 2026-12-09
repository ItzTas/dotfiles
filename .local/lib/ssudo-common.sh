# shellcheck shell=bash
#
# Shared by ssudo (sudo on a remote host over SSH) and lsudo (sudo on this
# machine): the password prompt, the wrong-password retry loop, the secret
# redaction filter and the plumbing that feeds the password to `sudo -S` and
# filters what the command prints. Sourced, never run.

readonly max_attempts=3

die() {
    printf '%s: %s\n' "${0##*/}" "$1" >&2
    exit "${2:-1}"
}

ask_password() {
    local prompt=$1 helper password

    for helper in "${SUDO_ASKPASS:-}" "${SSH_ASKPASS:-}"; do
        if [[ -n $helper && -x $helper ]]; then
            "$helper" "$prompt"
            return
        fi
    done

    if command -v zenity >/dev/null 2>&1; then
        zenity --password --title="$prompt" 2>/dev/null
        return
    fi

    if command -v rofi >/dev/null 2>&1; then
        rofi -dmenu -password -lines 0 -p "$prompt" </dev/null
        return
    fi

    read -rsp "$prompt: " password
    printf '\n' >&2
    printf '%s\n' "$password"
}

shell_quote() {
    printf "'%s'" "${1//\'/\'\\\'\'}"
}

# Replaces values that look like secrets with <redacted>, line by line and
# unbuffered so long-running commands still stream. GNU sed (the I flag).
redact() {
    local names='passw(or)?d|passphrase|_pass|pwd|secret|token|api[_-]?key|access[_-]?key|private[_-]?key|privkey|ed25519priv|app[_-]?key|license[_-]?key|encryption[_-]?key|signing[_-]?key|master[_-]?key|credential'
    sed -u -E \
        -e '/-----BEGIN [A-Z ]*PRIVATE KEY-----/,/-----END [A-Z ]*PRIVATE KEY-----/c\<redacted private key>' \
        -e "s/([A-Za-z0-9_.-]*($names)[A-Za-z0-9_.-]*[\"']?[[:space:]]*[:=][[:space:]]*[\"']?)[^\"'[:space:],}]+/\\1<redacted>/Ig" \
        -e 's#(://[^:/@[:space:]]+:)[^@[:space:]]+@#\1<redacted>@#g' \
        -e 's/eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+/<redacted>/g' \
        -e 's/(Bearer[[:space:]]+)[A-Za-z0-9._~+\/=-]+/\1<redacted>/Ig' \
        -e 's/\b(AKIA|ASIA)[0-9A-Z]{16}\b/<redacted>/g'
}

# What sudo prints when the password on stdin is wrong or missing, as opposed
# to sudo being unreachable or refusing for another reason.
password_rejected() {
    local output=$1
    [[ $output == *"incorrect password"* ||
        $output == *"Sorry, try again"* ||
        $output == *"no password was provided"* ||
        $output == *"password is required"* ||
        $output == *"authentication failure"* ]]
}

# The unfiltered output is only for a person at a terminal. A pipe or a file
# (an agent capturing the output, a log) never gets it, even when asked.
require_terminal_for_raw() {
    (($1)) || return 0
    [[ -t 1 ]] || die "--raw only works when the output goes to a terminal" 2
}

# Prompts until VALIDATOR accepts the password, up to max_attempts, and leaves
# it in the global `password`. VALIDATOR gets the password as its argument and
# returns 0 for a good one, 1 for a rejected one, and dies for anything else.
authenticate() {
    local prompt=$1 target=$2 validator=$3 attempt

    for ((attempt = 1; attempt <= max_attempts; attempt++)); do
        password=$(ask_password "$prompt") ||
            die "password prompt failed or was cancelled"
        [[ -n $password ]] || die "cancelled"

        "$validator" "$password" && return 0

        printf '%s: wrong password for %s (attempt %d/%d)\n' \
            "${0##*/}" "$target" "$attempt" "$max_attempts" >&2
    done

    password=""
    die "authentication failed on $target"
}

output_filter() {
    if (($1)); then
        cat
        return
    fi
    redact
}

# Runs COMMAND... (a `sudo -k -S ...` invocation, local or through ssh) with the
# global `password` as the first line of its stdin, followed by this script's
# stdin when that is not a terminal, so pipes into the command work. sudo's -k
# makes it ignore cached credentials, so it always consumes the password line
# and that line never leaks into what the command reads. stdout and stderr each
# go through the redaction filter unless RAW is 1. Returns COMMAND's status.
run_with_password() {
    local raw=$1 status stderr_filter
    shift

    # stderr gets its own filter on fd 4, opened here and not inside the
    # pipeline so its pid stays in this shell: after closing fd 4 the function
    # waits for it, and its last lines are printed before the script exits.
    exec 4> >(output_filter "$raw" >&2)
    stderr_filter=$!

    feed_stdin | "$@" 2>&4 | output_filter "$raw"
    status=${PIPESTATUS[1]}
    exec 4>&-
    wait "$stderr_filter" 2>/dev/null || true

    return "$status"
}

feed_stdin() {
    printf '%s\n' "$password"
    [[ -t 0 ]] || cat
}
