#!/bin/bash

log_info() {
    printf '[FABER] INFO: %s\n' "$*" >&2
}

log_success() {
    printf '[FABER] SUCCESS: %s\n' "$*" >&2
}

log_warn() {
    printf '[FABER] WARN: %s\n' "$*" >&2
}

log_error() {
    printf '[FABER] ERROR: %s\n' "$*" >&2
}

fail() {
    log_error "$@"
    exit 1
}
