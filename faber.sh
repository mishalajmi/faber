#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "$ROOT_DIR/lib/logging.sh"
source "$ROOT_DIR/lib/platform.sh"
source "$ROOT_DIR/lib/packages.sh"
source "$ROOT_DIR/lib/manifest.sh"
source "$ROOT_DIR/lib/resolver.sh"
source "$ROOT_DIR/lib/profiles.sh"
source "$ROOT_DIR/lib/interactive.sh"
source "$ROOT_DIR/handlers/package.sh"
source "$ROOT_DIR/lib/lifecycle.sh"

show_banner() {
    gum style \
        --foreground 79 \
        --border rounded \
        --border-foreground 79 \
        --padding "1 4" \
        --align center \
        "F A B E R" \
        "Workstation Provisioning"

    printf 'Platform: %s %s\n' "$DISTRO" "$VERSION"
    printf 'Architecture: %s\n' "$ARCH"
    printf 'Package Manager: %s\n' "$PACKAGE_MANAGER"

    echo
}

main() {
    local manifests
    local profiles
    local profile_id
    local profile
    local selection
    local defaults
    local unavailable
    local selected
    local plan

    local -a component_ids=()

    [[ "$EUID" -ne 0 ]] ||
        fail "Do not run Faber as root"

    detect_platform ||
        fail "Platform detection failed"

    manifests="$(load_manifests "$ROOT_DIR/modules")"

    validate_manifests <<< "$manifests" ||
        fail "Manifest validation failed"

    profiles="$(load_profiles "$ROOT_DIR/profiles")"

    validate_profiles "$manifests" <<< "$profiles" ||
        fail "Profile validation failed"

    show_banner

    profile_id="$(choose_profile "$profiles")" || {
        log_warn "Profile selection aborted"
        return 1
    }

    profile="$(get_profile "$profile_id" <<< "$profiles")"

    selection="$(resolve_profile_selection \
        "$manifests" <<< "$profile")"

    defaults="$(jq '.selected' <<< "$selection")"
    unavailable="$(jq -r '.unavailable[]' <<< "$selection")"

    if [[ -n "$unavailable" ]]; then
        log_warn "Unavailable profile components:"
        printf '%s\n' "$unavailable" >&2
    fi

    selected="$(choose_components \
        "$manifests" "$defaults")" || {
        log_warn "Component selection aborted"
        return 1
    }

    if [[ "$selected" == "[]" ]]; then
        log_info "No components selected"
        return 0
    fi

    mapfile -t component_ids < <(
        jq -r '.[]' <<< "$selected"
    )

    plan="$(resolve_dependencies \
        "${component_ids[@]}" \
        <<< "$manifests")"

    show_plan "$manifests" "$plan" "$selected"

    if ! gum confirm --default=false "Execute provisioning plan?"; then
        log_info "Provisioning cancelled"
        return 0
    fi

    execute_plan "$manifests" "$plan"
}

main "$@"
