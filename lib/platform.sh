#!/bin/bash

detect_platform() {
    case "$(uname -s)" in
        Linux)
            OS="linux"

            if [ ! -f /etc/os-release ]; then
                log_error 'Cannot identify Linux distribution\n' >&2
                return 1
            fi

            . /etc/os-release

            case "$ID" in
                pop|ubuntu)
                    DISTRO="$ID"
                    VERSION="${VERSION_ID:-unknown}"
                    PACKAGE_MANAGER="apt"
                    ;;
                *)
                    log_error 'Unsupported distribution: %s\n' "$ID" >&2
                    return 1
                    ;;
            esac
            ;;
        Darwin)
            OS="darwin"
            DISTRO="macos"
            VERSION="$(sw_vers -productVersion)"
            PACKAGE_MANAGER="brew"
            ;;
        *)
            log_error 'Unsupported operating system\n' >&2
            return 1
            ;;
    esac

    case "$(uname -m)" in
        x86_64)
            ARCH="amd64"
            ;;
        aarch64|arm64)
            ARCH="arm64"
            ;;
        *)
            log_error 'Unsupported architecture\n' >&2
            return 1
            ;;
    esac
}
