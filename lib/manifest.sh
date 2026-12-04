#!/usr/bin/env bash

load_manifests() (
    local directory="$1"
    local -a files

    if [[ ! -d "$directory" ]]; then
        log_error "Manifest directory not found: $directory"
        return 1
    fi

    shopt -s nullglob
    files=("$directory"/*.json)

    if (( ${#files[@]} == 0 )); then
        log_error "No manifests found in: $directory"
        return 1
    fi

    jq --slurp '.' "${files[@]}"
)

validate_manifests() {
    jq --exit-status '
        def nonempty_string:
            type == "string" and length > 0;

        def valid_packages:
            type == "object"
            and length > 0
            and all(to_entries[];
                (.key == "apt" or .key == "brew")
                and (.value | type == "array")
                and (.value | length > 0)
                and all(.value[]; nonempty_string)
            );

        def valid_component:
            type == "object"
            and (.id | nonempty_string)
            and (.name | nonempty_string)
            and (.type | nonempty_string)
            and (.packages | valid_packages)
            and (.dependencies | type == "array")
            and all(.dependencies[]; nonempty_string);

        def valid_module:
            type == "object"
            and (.id | nonempty_string)
            and (.name | nonempty_string)
            and (.components | type == "array")
            and all(.components[]; valid_component);

        type == "array"
        and length > 0
        and all(.[]; valid_module)
        and (
            map(.id) as $ids
            | ($ids | length) == ($ids | unique | length)
        )
        and (
            [.[] | .components[] | .id] as $ids
            | ($ids | length) == ($ids | unique | length)
        )
    ' >/dev/null
}

list_modules() {
    jq 'map({
        id,
        name,
        description
    })'
}

list_components() {
    jq '[.[].components[]]'
}

get_component() {
    local id="$1"

    jq --exit-status --arg id "$id" '
        [.[] | .components[] | select(.id == $id)]
        | .[0]
    '
}
