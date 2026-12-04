#!/usr/bin/env bash

package_installed() {
    local package="$1"

    case "$PACKAGE_MANAGER" in
        apt)
            [[ "$(dpkg-query -W \
                -f='${db:Status-Status}' \
                "$package" 2>/dev/null)" == "installed" ]]
            ;;
        brew)
            [[ -n "$(brew list --formula --versions \
                "$package" 2>/dev/null)" ]]
            ;;
        *)
            return 1
            ;;
    esac
}

install_packages() {
    local package
    local -a missing=()

    for package in "$@"; do
        if package_installed "$package"; then
            log_info "$package is already installed"
        else
            missing+=("$package")
        fi
    done

    if (( ${#missing[@]} == 0 )); then
        return 0
    fi

    case "$PACKAGE_MANAGER" in
        apt)
            sudo apt-get install "${missing[@]}"
            ;;
        brew)
            brew install --formula "${missing[@]}"
            ;;
        *)
            log_error "Unsupported package manager: $PACKAGE_MANAGER"
            return 1
            ;;
    esac
}

install_casks() {
    if [[ "$PACKAGE_MANAGER" != "brew" ]]; then
        log_error "Casks are only supported on macOS"
        return 1
    fi

    local package
    local -a missing=()

    for package in "$@"; do
        if [[ -n "$(brew list --cask --versions \
            "$package" 2>/dev/null)" ]]; then
            log_info "$package is already installed"
        else
            missing+=("$package")
        fi
    done

    if (( ${#missing[@]} == 0 )); then
        return 0
    fi

    brew install --cask "${missing[@]}"
}

update_packages() {
    case "$PACKAGE_MANAGER" in
        apt)
            sudo apt-get update
            ;;
        brew)
            brew update
            ;;
        *)
            log_error "Unsupported package manager: $PACKAGE_MANAGER"
            return 1
            ;;
    esac
}
