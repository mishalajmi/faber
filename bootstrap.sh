#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"


source "$ROOT_DIR/lib/logging.sh"
source "$ROOT_DIR/lib/platform.sh"

has_command() {
    command -v "$1" >/dev/null 2>&1
}


install_deb() (
    url="$1"
    checksum="$2"

    tmp_dir="$(mktemp -d)"
    trap 'rm -rf "$tmp_dir"' EXIT

    package="$tmp_dir/package.deb"

    curl -fsSL "$url" -o "$package"

    printf '%s  %s\n' "$checksum" "$package" |
        sha256sum --check

    chmod 755 "$tmp_dir"
    chmod 644 "$package"

    sudo apt-get install "$package"
)

install_linux_tool() {
    name="$1"
    url="$2"
    checksum="$3"

    if has_command "$name"; then
        info "$name is already installed"
        return
    fi

    candidate="$(LC_ALL=C apt-cache policy "$name" |
        awk '/Candidate:/ { print $2; exit }')"

    if [ -n "$candidate" ] && [ "$candidate" != "(none)" ]; then
        sudo apt-get install "$name"
    else
        log_info "Installing $name from its official release"
        install_deb "$url" "$checksum"
    fi
}

bootstrap_linux() {
    log_info "Installing Linux prerequisites"

    sudo apt-get update
    sudo apt-get install bash curl ca-certificates git jq

    GUM_VERSION="0.17.0"

    case "$ARCH" in
        amd64)
            GUM_SHA256="4c59b09c7248ea03c1544a11506b1152b1d8bd20e602fb2c2e9d158204d1f490"
            ;;
        arm64)
            GUM_SHA256="9ae145bdd738f65e843f904957496d5aea1c2c182f3f1999b609ed9627f6a68e"
            ;;
    esac

    install_linux_tool gum \
        "https://github.com/charmbracelet/gum/releases/download/v${GUM_VERSION}/gum_${GUM_VERSION}_${ARCH}.deb" \
        "$GUM_SHA256"

    BASH_BIN="/bin/bash"
}

bootstrap_macos() {
    log_info "Installing macOS prerequisites"

    if ! has_command brew; then
        if [ -x /opt/homebrew/bin/brew ]; then
            eval "$(/opt/homebrew/bin/brew shellenv bash)"
        elif [ -x /usr/local/bin/brew ]; then
            eval "$(/usr/local/bin/brew shellenv bash)"
        else
            fail "Install Homebrew from https://brew.sh and rerun bootstrap"
        fi
    fi

    brew install bash gum git jq

    BASH_BIN="$(brew --prefix bash)/bin/bash"
}

main() {
    [ "$EUID" -ne 0 ] ||
        fail "Do not run Faber as root"

    detect_platform

    log_info "Platform: $DISTRO $VERSION ($ARCH)"

    case "$OS" in
        linux) bootstrap_linux ;;
        darwin) bootstrap_macos ;;
    esac

    [ -x "$BASH_BIN" ] ||
        fail "Bash installation not found"

    "$BASH_BIN" -c '(( BASH_VERSINFO[0] >= 5 ))' ||
        fail "Faber requires Bash 5 or newer"

    for dependency in git gum jq; do
        has_command "$dependency" ||
            fail "Missing dependency: $dependency"
    done

    log_info "Bootstrap complete"

    exec "$BASH_BIN" "$ROOT_DIR/faber.sh" "$@"
}

main "$@"
