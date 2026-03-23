#!/usr/bin/env bash
# log_rotation.sh - Rotate, compress, and clean up log files
# Can be run as a standalone script or scheduled via cron

set -euo pipefail

# --- Configuration ---
LOG_DIRS="${LOG_DIRS:-/var/log}"
MAX_SIZE_MB="${MAX_SIZE_MB:-100}"
RETAIN_DAYS="${RETAIN_DAYS:-14}"
COMPRESS_DAYS="${COMPRESS_DAYS:-3}"
AUDIT_LOG="${AUDIT_LOG:-/var/log/log_rotation_audit.log}"

audit() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$AUDIT_LOG" 2>/dev/null || true
}

rotate_large_log() {
    local logfile="$1"
    local size_mb
    size_mb=$(du -m "$logfile" 2>/dev/null | cut -f1 || echo 0)

    if [[ $size_mb -ge $MAX_SIZE_MB ]]; then
        local rotated="${logfile}.$(date '+%Y%m%d_%H%M%S')"
        mv "$logfile" "$rotated"
        touch "$logfile"

        # Re-open file descriptors for running processes
        if command -v logrotate &>/dev/null; then
            logrotate --force /etc/logrotate.conf &>/dev/null || true
        fi

        # Compress immediately
        gzip "$rotated"
        audit "Rotated large log: $logfile (${size_mb}MB) -> ${rotated}.gz"
    fi
}

compress_old_logs() {
    local log_dir="$1"
    local count=0

    while IFS= read -r logfile; do
        if [[ -f "$logfile" && ! "$logfile" =~ \.gz$ && ! "$logfile" =~ \.bz2$ ]]; then
            gzip "$logfile"
            audit "Compressed: ${logfile}.gz"
            ((count++))
        fi
    done < <(find "$log_dir" -name "*.log.*" -mtime "+${COMPRESS_DAYS}" -maxdepth 3 2>/dev/null)

    [[ $count -gt 0 ]] && audit "Compressed $count log file(s) in $log_dir"
}

cleanup_old_logs() {
    local log_dir="$1"
    local count=0

    while IFS= read -r logfile; do
        rm -f "$logfile"
        audit "Deleted old log: $logfile"
        ((count++))
    done < <(find "$log_dir" \( -name "*.gz" -o -name "*.bz2" \) \
        -mtime "+${RETAIN_DAYS}" -maxdepth 3 2>/dev/null)

    [[ $count -gt 0 ]] && audit "Deleted $count expired log file(s) from $log_dir"
}

scan_for_large_logs() {
    local log_dir="$1"

    while IFS= read -r logfile; do
        rotate_large_log "$logfile"
    done < <(find "$log_dir" -name "*.log" -type f -maxdepth 3 2>/dev/null)
}

show_report() {
    echo "================================="
    echo "  Log Rotation Report"
    echo "================================="
    for log_dir in $LOG_DIRS; do
        local total_size
        total_size=$(du -sh "$log_dir" 2>/dev/null | cut -f1 || echo "N/A")
        local file_count
        file_count=$(find "$log_dir" -name "*.log*" -maxdepth 3 2>/dev/null | wc -l)
        echo "  Dir: $log_dir"
        echo "    Size: $total_size | Files: $file_count"
    done
    echo "================================="
}

main() {
    audit "=== Log rotation started ==="

    for log_dir in $LOG_DIRS; do
        if [[ ! -d "$log_dir" ]]; then
            audit "WARNING: Directory not found: $log_dir"
            continue
        fi

        audit "Processing: $log_dir"
        scan_for_large_logs "$log_dir"
        compress_old_logs "$log_dir"
        cleanup_old_logs "$log_dir"
    done

    show_report
    audit "=== Log rotation complete ==="
}

main "$@"
