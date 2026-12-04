#!/usr/bin/env bash

package_installed() {
    local package="$1"
    local status
    local installed
    local name
    local rc

    case "$PACKAGE_MANAGER" in
        apt)
            if status="$(dpkg-query -W \
                -f='${db:Status-Status}' \
                "$package" 2>/dev/null)"; then

                [[ "$status" == "installed" ]]
            else
                rc=$?

                if (( rc == 1 )); then
                    return 1
                fi

                log_error "Failed to inspect package: $package"
                return 2
            fi
            ;;
        brew)
            installed="$(brew list --formula)" || {
                log_error "Failed to inspect Homebrew packages"
                return 2
            }

            while IFS= read -r name; do
                if [[ "$name" == "$package" ]]; then
                    return 0
                fi
            done <<< "$installed"

            return 1
            ;;
        *)
            log_error "Unsupported package manager: $PACKAGE_MANAGER"
            return 2
            ;;
    esac
}

install_packages() {
    local package
    local -a missing=()
    local rc

    for package in "$@"; do
      if package_installed "$package"; then
         log_info "$package is already installed"
      else
        rc=$?

        if (( rc == 1 )); then
            missing+=("$package")
        else
            return "$rc"
        fi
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
