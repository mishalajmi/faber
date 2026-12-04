#!/usr/bin/env bash

execute_component() {
    local component="$1"
    local id
    local type
    local rc

    id="$(jq -er '.id' <<< "$component")" || return 1
    type="$(jq -er '.type' <<< "$component")" || return 1

    log_info "Processing $id"

    case "$type" in
        package)
            if package_check "$component"; then
                log_info "$id is already installed"
            else
                rc=$?

                if (( rc != 1 )); then
                    log_error "Inspection failed: $id"
                    return 1
                fi

                package_install "$component" || {
                    log_error "Installation failed: $id"
                    return 1
                }
            fi

            package_configure "$component" || {
                log_error "Configuration failed: $id"
                return 1
            }

            package_verify "$component" || {
                log_error "Verification failed: $id"
                return 1
            }
            ;;
        *)
            log_error "Unsupported component type: $type"
            return 1
            ;;
    esac

    log_success "$id completed"
}

execute_plan() {
    local manifests="$1"
    local plan="$2"
    local component
    local id
    local ids

    ids="$(jq -r '.[]' <<< "$plan")" || return 1

    if [[ -z "$ids" ]]; then
        log_info "Execution plan is empty"
        return 0
    fi

    local -a components=()

    mapfile -t components <<< "$ids"

    for id in "${components[@]}"; do
        component="$(get_component "$id" <<< "$manifests")" || {
           log_error "Component not found: $id"
           return 1
        }

        execute_component "$component" || {
           log_error "Execution stopped at: $id"
           return 1
        }
    done
    
    log_success "Execution plan completed"
}
