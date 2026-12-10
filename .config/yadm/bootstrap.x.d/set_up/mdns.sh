#!/usr/bin/env bash

_install_packages() {
    if pacman -Q avahi nss-mdns &>/dev/null; then
        return
    fi
    yes | paru -S --needed avahi nss-mdns
}

_disable_resolved_mdns() {
    local dropin="/etc/systemd/resolved.conf.d/no-mdns.conf"
    local content=$'[Resolve]\nMulticastDNS=no'

    if [[ "$(cat "$dropin" 2>/dev/null)" == "$content" ]]; then
        return
    fi

    sudo mkdir -p "$(dirname "$dropin")"
    echo "$content" | sudo tee "$dropin" >/dev/null
    sudo systemctl try-restart systemd-resolved
}

_add_nsswitch_mdns() {
    local nsswitch="/etc/nsswitch.conf"

    if grep -qE '^hosts:.*\bmdns' "$nsswitch"; then
        return
    fi

    echo "Adding mdns_minimal to $nsswitch"
    sudo sed -i -E 's/^hosts:(\s+mymachines)?/& mdns_minimal [NOTFOUND=return]/' "$nsswitch"
}

_set_up() {
    _install_packages
    _disable_resolved_mdns
    _add_nsswitch_mdns
    sudo systemctl enable avahi-daemon
    sudo systemctl restart avahi-daemon
}

_set_up
