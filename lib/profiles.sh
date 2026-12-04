#!/usr/bin/env bash

load_profiles() (
    local directory="$1"
    local -a files

    if [[ ! -d "$directory" ]]; then
        log_error "Profile directory not found: $directory"
        return 1
    fi

    shopt -s nullglob
    files=("$directory"/*.json)

    if (( ${#files[@]} == 0 )); then
        log_error "No profiles found in: $directory"
        return 1
    fi

    jq --slurp '.' "${files[@]}"
)

validate_profiles() {
    local manifests="$1"

    jq --exit-status --argjson manifests "$manifests" '
        def nonempty_string:
            type == "string" and length > 0;

        def valid_profile:
            type == "object"
            and (.id | nonempty_string)
            and (.name | nonempty_string)
            and (.components | type == "array")
            and all(.components[]; nonempty_string)
            and (
                .components as $ids
                | ($ids | length) == ($ids | unique | length)
            );

        INDEX($manifests[] | .components[]; .id) as $registry

        | type == "array"
        and length > 0
        and all(.[]; valid_profile)
        and (
            map(.id) as $ids
            | ($ids | length) == ($ids | unique | length)
        )
        and all(.[].components[];
            . as $id
            | if $registry[$id] == null then
                error("Unknown profile component: " + $id)
              else
                true
              end
        )
    ' >/dev/null
}

list_profiles() {
    jq 'map({
        id,
        name,
        description
    })'
}

get_profile() {
    local id="$1"

    jq --exit-status --arg id "$id" '
        [.[] | select(.id == $id)]
        | .[0]
    '
}

get_profile_components() {
    jq --exit-status '.components'
}
