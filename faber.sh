#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"


source "$ROOT_DIR/lib/logging.sh"
source "$ROOT_DIR/lib/platform.sh"
source "$ROOT_DIR/lib/packages.sh"

detect_platform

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
printf 'Bash: %s\n' "$BASH_VERSION"

gum --version

echo
gum confirm "Continue to workstation provisioning?" || exit 0

echo "Provisioning modules are not implemented yet."
