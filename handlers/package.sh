#!/usr/bin/env bash

package_names() {
    get_component_packages <<< "$1" |
        jq -er '
            .[]
            | if test("\\A[A-Za-z0-9][A-Za-z0-9+_.:@-]*\\z") then
                .
              else
                error("Invalid package name: " + .)
              end
        '
}

package_check() {
    local component="$1"
    local names
    local package
    local rc
    local missing=0

    names="$(package_names "$component")" || return 2

    while IFS= read -r package; do
        if package_installed "$package"; then
            continue
        else
            rc=$?

            if (( rc == 1 )); then
                missing=1
            else
                return 2
            fi
        fi
    done <<< "$names"

    return "$missing"
}

package_install() {
    local component="$1"
    local names
    local -a packages=()

    names="$(package_names "$component")" || return 1

    mapfile -t packages <<< "$names"

    install_packages "${packages[@]}"
}

package_configure() {
    local component="$1"

    if jq -e 'has("configuration")' \
        <<< "$component" >/dev/null; then
        log_error "Package configuration is not supported yet"
        return 1
    fi

    return 0
}

package_verify() {
    package_check "$1"
}
