#!/usr/bin/env bash

choose_items() {
    local header="$1"
    local items="$2"
    local defaults="$3"
    local mode="$4"

    local options_text
    local preselected
    local result

    local -a options=()
    local -a flags=()

    options_text="$(jq -r '
        .[] | "\(.name) [\(.id)]\t\(.id)"
    ' <<< "$items")" || return 1

    if [[ -z "$options_text" ]]; then
        printf '[]\n'
        return 0
    fi

    mapfile -t options <<< "$options_text"

    preselected="$(jq -r \
        --argjson defaults "$defaults" '
        .[]
        | select(.id as $id | $defaults | index($id) != null)
        | "\(.name) [\(.id)]"
    ' <<< "$items")" || return 1

    if [[ "$mode" == "multiple" ]]; then
        flags+=(--no-limit)
    fi

    result="$(gum choose \
        --header "$header" \
        --label-delimiter=$'\t' \
        "${flags[@]}" \
        -- "${options[@]}" \
        <<< "$preselected")" || return 1

    jq -Rsc '
        split("\n")
        | map(select(length > 0))
    ' <<< "$result"
}

choose_profile() {
    local profiles="$1"
    local result

    result="$(choose_items \
        "Select a machine profile" \
        "$profiles" \
        '[]' \
        single)" || return 1

    jq -er '.[0]' <<< "$result"
}

choose_components() {
    local manifests="$1"
    local defaults="$2"

    local available
    local default_modules
    local selected_modules
    local selected_components='[]'

    local module_id
    local module
    local module_name
    local components
    local selection

    local -a module_ids=()

    available="$(jq \
        --arg manager "$PACKAGE_MANAGER" '
        map(
            .components |= map(
                select(.packages | has($manager))
            )
        )
        | map(select(.components | length > 0))
    ' <<< "$manifests")" || return 1

    default_modules="$(jq \
        --argjson defaults "$defaults" '
        [
            .[]
            | select(
                any(.components[];
                    .id as $id
                    | $defaults
                    | index($id) != null
                )
            )
            | .id
        ]
    ' <<< "$available")" || return 1

    selected_modules="$(choose_items \
        "Select modules" \
        "$available" \
        "$default_modules" \
        multiple)" || return 1

    if [[ "$selected_modules" == "[]" ]]; then
        printf '[]\n'
        return 0
    fi

    mapfile -t module_ids < <(
        jq -r '.[]' <<< "$selected_modules"
    )

    for module_id in "${module_ids[@]}"; do
        module="$(jq -e \
            --arg id "$module_id" '
            .[] | select(.id == $id)
        ' <<< "$available")" || return 1

        module_name="$(jq -r '.name' <<< "$module")" ||
            return 1

        components="$(jq '.components' <<< "$module")" ||
            return 1

        selection="$(choose_items \
            "$module_name / Select components" \
            "$components" \
            "$defaults" \
            multiple)" || return 1

        selected_components="$(jq \
            --argjson selection "$selection" \
            '. + $selection' \
            <<< "$selected_components")" || return 1
    done

    printf '%s\n' "$selected_components"
}

show_plan() {
    local manifests="$1"
    local plan="$2"
    local selected="$3"

    echo

    gum style \
        --foreground 79 \
        --bold \
        "Execution Plan"

    jq -r \
        --argjson manifests "$manifests" \
        --argjson selected "$selected" \
        --arg manager "$PACKAGE_MANAGER" '

        INDEX($manifests[] | .components[]; .id) as $registry

        | .[] as $id
        | $registry[$id] as $component

        | (
            if ($selected | index($id)) != null then
                "Selected"
            else
                "Dependency"
            end
        ) as $reason

        | "\($component.name) [\($reason)]"
          + "\n  Packages: "
          + ($component.packages[$manager] | join(", "))
    ' <<< "$plan"

    echo
}
