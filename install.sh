#!/bin/sh
# atria: install or update. Run as root on the router.
base=${ATRIA_BASE:-https://github.com/jonlycos/atria-gw-public/releases/latest/download}
bin=/usr/bin/atria-srv
init=/etc/init.d/atria-gw
new=/tmp/atria-new/atria-srv
log=/tmp/atria-install.log

fail() { echo "error: $*" >&2; exit 1; }

get() { # url file: any downloader that works on this router
    { command -v wget >/dev/null 2>&1 && wget -q -T 60 -O "$2" "$1" 2>/dev/null; } ||
    { command -v uclient-fetch >/dev/null 2>&1 && uclient-fetch -q -T 60 -O "$2" "$1" 2>/dev/null; } ||
    { command -v curl >/dev/null 2>&1 && curl -fsSL -m 300 -o "$2" "$1"; }
}

version_up() { # the new server answers on its web port
    port=$(sed -n 's/^port=//p' /etc/atria/config 2>/dev/null | tail -n 1)
    get "http://127.0.0.1:${port:-8084}/api/version" /tmp/atria-new/v 2>/dev/null && grep -q version /tmp/atria-new/v
}

stop_atria() {
    [ -x "$init" ] && "$init" stop >/dev/null 2>&1
    killall atria-srv 2>/dev/null
    sleep 2
}

start_atria() {
    if [ -x "$init" ]; then "$init" start; else "$bin" >/tmp/atria-srv.log 2>&1 </dev/null & fi
}

# Boot service and web files, only when they are missing. Nothing existing is overwritten.
ensure_service() {
    [ -d /etc/atria/templates ] || { mkdir -p /etc/atria && "$bin" --install-web </dev/null; }
    [ ! -e "$init" ] && [ -f /etc/rc.common ] || return 0
    cat >"$init.new" <<'SERVICE'
#!/bin/sh /etc/rc.common
# Install as /etc/init.d/atria-gw (mode 755); binary at /usr/bin/atria-srv, config in /etc/atria/.
START=95
USE_PROCD=1

start_service() {
    procd_open_instance
    procd_set_param command /usr/bin/atria-srv -c /etc/atria/config
    procd_set_param respawn 3600 5 0 # never give up
    procd_set_param stderr 1
    procd_close_instance
}
SERVICE
    chmod 755 "$init.new" && mv "$init.new" "$init" && "$init" enable
}

flash() {
    cp "$new" "$bin.new" && chmod 755 "$bin.new" && sync && mv "$bin.new" "$bin" && sync && return 0
    rm -f "$bin.new"
    return 1
}

# Upgrade of a version without self update: try from RAM, write the flash only when it answers.
swap() {
    trap '' HUP PIPE
    stop_atria
    "$new" -c /etc/atria/config >/tmp/atria-srv.log 2>&1 </dev/null &
    good=0
    i=0
    while [ $i -lt 24 ] && [ $good -lt 6 ]; do
        sleep 5
        if version_up; then good=$((good + 1)); else good=0; fi
        i=$((i + 1))
    done
    stop_atria
    if [ $good -ge 6 ] && flash; then
        "$bin" --install-web && echo "installed $("$bin" --version)" || echo "installed, web not updated"
        ensure_service
    else
        echo "failed, keeping the previous version"
    fi
    start_atria
    rm -rf /tmp/atria-new
}

main() {
    [ "$(id -u)" = 0 ] || fail "run as root"
    [ -f /etc/openwrt_release ] || fail "not OpenWrt"
    . /etc/openwrt_release
    case "$DISTRIB_ARCH" in
        mipsel_*) arch=mipsel ;;
        mips_*) arch=mips ;;
        *) fail "no build for $DISTRIB_ARCH" ;;
    esac
    mkdir -p /tmp/atria-new || fail "no /tmp"
    echo "checking latest version ($arch)..."
    if ! get "$base/atria-srv-$arch.sha256" /tmp/atria-new/sum; then
        echo "no HTTPS support, installing it"
        echo "running: opkg update (may take a few minutes)"
        opkg update </dev/null
        echo "running: opkg install ca-bundle libustream-mbedtls"
        opkg install ca-bundle libustream-mbedtls </dev/null
        get "$base/atria-srv-$arch.sha256" /tmp/atria-new/sum || fail "cannot download (network? clock?)"
    fi
    want=$(cut -d' ' -f1 /tmp/atria-new/sum)
    if [ "$want" = "$(sha256sum "$bin" 2>/dev/null | cut -d' ' -f1)" ]; then
        rm -rf /tmp/atria-new
        ensure_service
        pidof atria-srv >/dev/null || start_atria
        echo "already up to date"
        exit 0
    fi

    if "$bin" --version 2>/dev/null </dev/null | grep -q '^atria '; then
        ensure_service
        # It updates itself, with a longer trial and rollback.
        cp "$bin" /tmp/atria-updater && /tmp/atria-updater --update >/dev/null 2>&1 </dev/null &
        rm -rf /tmp/atria-new
        echo "updating, follow /tmp/atria-update.log"
        exit 0
    fi

    echo "downloading..."
    get "$base/atria-srv-$arch" "$new" || fail "download failed"
    [ "$(sha256sum "$new" | cut -d' ' -f1)" = "$want" ] || fail "bad checksum"
    chmod 755 "$new"
    "$new" --version </dev/null || fail "does not run here"

    if [ -x "$bin" ]; then
        swap >"$log" 2>&1 </dev/null &
        echo "updating, follow $log"
        exit 0
    fi

    echo "installing..."
    flash || fail "cannot write $bin"
    rm -rf /tmp/atria-new
    # The first start installs web, settings and the boot service.
    "$bin" >/tmp/atria-srv.log 2>&1 </dev/null &
    pid=$!
    sleep 5
    ensure_service
    if [ -x "$init" ]; then
        kill $pid 2>/dev/null
        sleep 1
        "$init" start
    fi
    echo "installed $("$bin" --version), web on port 8084 (admin / admin: change the password)"
}

main
