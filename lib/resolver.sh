#!/usr/bin/env bash

component_supported() {
    jq --exit-status \
        --arg manager "$PACKAGE_MANAGER" '
        if .type == "package" then
            .packages | has($manager)
        else
            error("Unsupported component type: " + .type)
        end
    ' >/dev/null
}

get_component_packages() {
    jq --exit-status \
        --arg manager "$PACKAGE_MANAGER" '
        if .type != "package" then
            error("Unsupported component type: " + .type)
        elif (.packages | has($manager)) then
            .packages[$manager]
        else
            error("Component unavailable for: " + $manager)
        end
    '
}

resolve_dependencies() {
    jq --exit-status \
        --arg manager "$PACKAGE_MANAGER" \
        --args '
        def visit($id; $registry; $manager; $path):
            if .done[$id] then
                .

            elif ($path | index($id)) != null then
                error(
                    "Circular dependency: " +
                    (($path + [$id]) | join(" -> "))
                )

            elif $registry[$id] == null then
                error("Unknown component: " + $id)

            else
                $registry[$id] as $component

                | if $component.type != "package" then
                    error(
                        "Unsupported component type: " +
                        $component.type
                    )

                  elif ($component.packages | has($manager) | not) then
                    error(
                        "Component unavailable on " +
                        $manager + ": " + $id
                    )

                  else
                    reduce $component.dependencies[] as $dependency (.;
                        visit(
                            $dependency;
                            $registry;
                            $manager;
                            $path + [$id]
                        )
                    )
                    | .done[$id] = true
                    | .order += [$id]
                  end
            end;

        INDEX(.[] | .components[]; .id) as $registry

        | reduce $ARGS.positional[] as $id (
            {
                done: {},
                order: []
            };
            visit($id; $registry; $manager; [])
        )

        | .order
    ' -- "$@"
}

resolve_profile_selection() {
    local manifests="$1"

    jq --exit-status \
        --argjson manifests "$manifests" \
        --arg manager "$PACKAGE_MANAGER" '

        INDEX($manifests[] | .components[]; .id) as $registry

        | reduce .components[] as $id (
            {
                selected: [],
                unavailable: []
            };

            if $registry[$id] == null then
                error("Unknown component: " + $id)

            elif ($registry[$id].packages | has($manager)) then
                .selected += [$id]

            else
                .unavailable += [$id]
            end
        )
    '
}
