#!/usr/bin/env bash
# backup.sh - Automated backup script with rotation and logging
# Supports local and remote (rsync) destinations

set -euo pipefail

# --- Configuration ---
BACKUP_SOURCE="${BACKUP_SOURCE:-/home}"
BACKUP_DEST="${BACKUP_DEST:-/backup}"
BACKUP_PREFIX="${BACKUP_PREFIX:-backup}"
RETAIN_DAYS="${RETAIN_DAYS:-30}"
LOG_FILE="${LOG_FILE:-/var/log/backup.log}"
COMPRESS="${COMPRESS:-true}"
REMOTE_HOST="${REMOTE_HOST:-}"
REMOTE_USER="${REMOTE_USER:-}"
REMOTE_PATH="${REMOTE_PATH:-}"

# --- Logging ---
log() {
    local level="$1"
    shift
    local msg="$*"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $msg" | tee -a "$LOG_FILE"
}

# --- Check dependencies ---
check_deps() {
    local missing=()
    for cmd in tar rsync find du; do
        command -v "$cmd" &>/dev/null || missing+=("$cmd")
    done
    if [[ ${#missing[@]} -gt 0 ]]; then
        log "ERROR" "Missing required tools: ${missing[*]}"
        exit 1
    fi
}

# --- Create backup ---
create_backup() {
    local timestamp
    timestamp=$(date '+%Y%m%d_%H%M%S')
    local backup_name="${BACKUP_PREFIX}_${timestamp}"
    local backup_path

    mkdir -p "$BACKUP_DEST"

    log "INFO" "Starting backup: $BACKUP_SOURCE -> $BACKUP_DEST"
    log "INFO" "Backup name: $backup_name"

    if [[ "$COMPRESS" == "true" ]]; then
        backup_path="${BACKUP_DEST}/${backup_name}.tar.gz"
        tar -czf "$backup_path" \
            --exclude='*.tmp' \
            --exclude='*.cache' \
            --exclude='.git' \
            -C "$(dirname "$BACKUP_SOURCE")" \
            "$(basename "$BACKUP_SOURCE")" 2>&1 | log "DEBUG"
    else
        backup_path="${BACKUP_DEST}/${backup_name}"
        mkdir -p "$backup_path"
        rsync -av --delete \
            --exclude='*.tmp' \
            --exclude='.git' \
            "$BACKUP_SOURCE/" "$backup_path/" 2>&1 | log "DEBUG"
    fi

    local size
    size=$(du -sh "$backup_path" | cut -f1)
    log "INFO" "Backup complete: $backup_path ($size)"

    echo "$backup_path"
}

# --- Sync to remote ---
sync_remote() {
    local backup_path="$1"

    if [[ -z "$REMOTE_HOST" ]]; then
        return 0
    fi

    log "INFO" "Syncing to remote: ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}"
    rsync -avz --progress \
        "$backup_path" \
        "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/" 2>&1 | log "DEBUG"
    log "INFO" "Remote sync complete"
}

# --- Rotate old backups ---
rotate_backups() {
    log "INFO" "Rotating backups older than ${RETAIN_DAYS} days"
    local count=0

    while IFS= read -r old_backup; do
        rm -rf "$old_backup"
        log "INFO" "Deleted old backup: $old_backup"
        ((count++))
    done < <(find "$BACKUP_DEST" -name "${BACKUP_PREFIX}_*" \
        -mtime "+${RETAIN_DAYS}" -maxdepth 1 2>/dev/null)

    log "INFO" "Rotation complete: removed $count backup(s)"
}

# --- Show backup summary ---
show_summary() {
    local backup_count
    backup_count=$(find "$BACKUP_DEST" -name "${BACKUP_PREFIX}_*" -maxdepth 1 2>/dev/null | wc -l)
    local total_size
    total_size=$(du -sh "$BACKUP_DEST" 2>/dev/null | cut -f1 || echo "N/A")

    echo ""
    echo "====================================="
    echo "  Backup Summary"
    echo "====================================="
    echo "  Destination: $BACKUP_DEST"
    echo "  Total Backups: $backup_count"
    echo "  Total Size: $total_size"
    echo "  Retention: ${RETAIN_DAYS} days"
    echo "====================================="
}

# --- Main ---
main() {
    log "INFO" "=== Backup Job Started ==="
    check_deps

    local backup_path
    backup_path=$(create_backup)
    sync_remote "$backup_path"
    rotate_backups
    show_summary

    log "INFO" "=== Backup Job Complete ==="
}

main "$@"
