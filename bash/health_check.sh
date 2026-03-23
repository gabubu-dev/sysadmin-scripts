#!/usr/bin/env bash
# health_check.sh - System health monitoring for disk, CPU, memory, and services
# Sends alerts when thresholds are exceeded

set -euo pipefail

# --- Thresholds ---
DISK_WARN=80
DISK_CRIT=90
CPU_WARN=80
CPU_CRIT=95
MEM_WARN=85
MEM_CRIT=95

# --- Services to monitor (space-separated) ---
SERVICES="${SERVICES:-ssh cron}"

# --- Alert settings ---
ALERT_EMAIL="${ALERT_EMAIL:-}"
LOG_FILE="${LOG_FILE:-/var/log/health_check.log}"

# --- Colors ---
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m'

STATUS_OK=0
STATUS_WARN=1
STATUS_CRIT=2

declare -a ALERTS=()

log() {
    local level="$1"
    shift
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$level] $*" | tee -a "$LOG_FILE" 2>/dev/null || true
}

color_status() {
    local pct="$1"
    local warn="$2"
    local crit="$3"

    if [[ $pct -ge $crit ]]; then
        echo -e "${RED}${pct}%${NC}"
    elif [[ $pct -ge $warn ]]; then
        echo -e "${YELLOW}${pct}%${NC}"
    else
        echo -e "${GREEN}${pct}%${NC}"
    fi
}

check_disk() {
    echo "=== Disk Usage ==="
    local overall_status=$STATUS_OK

    while IFS= read -r line; do
        local device mountpoint pct
        device=$(echo "$line" | awk '{print $1}')
        mountpoint=$(echo "$line" | awk '{print $6}')
        pct=$(echo "$line" | awk '{print $5}' | tr -d '%')

        [[ "$device" == "tmpfs" || "$device" == "udev" ]] && continue

        local status_str
        status_str=$(color_status "$pct" "$DISK_WARN" "$DISK_CRIT")

        printf "  %-30s %-20s %s\n" "$device" "$mountpoint" "$status_str"

        if [[ $pct -ge $DISK_CRIT ]]; then
            ALERTS+=("CRITICAL: Disk $mountpoint at ${pct}% (threshold: ${DISK_CRIT}%)")
            overall_status=$STATUS_CRIT
        elif [[ $pct -ge $DISK_WARN ]]; then
            ALERTS+=("WARNING: Disk $mountpoint at ${pct}% (threshold: ${DISK_WARN}%)")
            [[ $overall_status -lt $STATUS_WARN ]] && overall_status=$STATUS_WARN
        fi
    done < <(df -h --output=source,size,used,avail,pcent,target 2>/dev/null | tail -n +2)

    echo ""
    return $overall_status
}

check_cpu() {
    echo "=== CPU Usage ==="

    # Average CPU usage over 3 seconds
    local cpu_idle
    cpu_idle=$(top -bn3 -d1 | grep "Cpu(s)" | tail -1 | awk '{print $8}' | cut -d'.' -f1 || echo "0")
    local cpu_pct=$((100 - cpu_idle))

    local load_avg
    load_avg=$(cat /proc/loadavg | awk '{print $1, $2, $3}')

    local status_str
    status_str=$(color_status "$cpu_pct" "$CPU_WARN" "$CPU_CRIT")

    printf "  CPU Usage:  %s\n" "$status_str"
    printf "  Load Avg:   %s (1/5/15 min)\n\n" "$load_avg"

    if [[ $cpu_pct -ge $CPU_CRIT ]]; then
        ALERTS+=("CRITICAL: CPU at ${cpu_pct}% (threshold: ${CPU_CRIT}%)")
        return $STATUS_CRIT
    elif [[ $cpu_pct -ge $CPU_WARN ]]; then
        ALERTS+=("WARNING: CPU at ${cpu_pct}% (threshold: ${CPU_WARN}%)")
        return $STATUS_WARN
    fi
    return $STATUS_OK
}

check_memory() {
    echo "=== Memory Usage ==="

    local mem_total mem_used mem_free mem_available mem_pct
    read -r mem_total mem_used mem_free _ _ mem_available < <(
        free -m | awk '/^Mem:/{print $2, $3, $4, $5, $6, $7}'
    )

    mem_pct=$(( (mem_used * 100) / mem_total ))

    local status_str
    status_str=$(color_status "$mem_pct" "$MEM_WARN" "$MEM_CRIT")

    printf "  Memory:     %s  (%s MB used / %s MB total)\n" "$status_str" "$mem_used" "$mem_total"
    printf "  Available:  %s MB\n\n" "$mem_available"

    if [[ $mem_pct -ge $MEM_CRIT ]]; then
        ALERTS+=("CRITICAL: Memory at ${mem_pct}% (threshold: ${MEM_CRIT}%)")
        return $STATUS_CRIT
    elif [[ $mem_pct -ge $MEM_WARN ]]; then
        ALERTS+=("WARNING: Memory at ${mem_pct}% (threshold: ${MEM_WARN}%)")
        return $STATUS_WARN
    fi
    return $STATUS_OK
}

check_services() {
    echo "=== Service Status ==="

    for service in $SERVICES; do
        if systemctl is-active --quiet "$service" 2>/dev/null; then
            printf "  %-30s %s\n" "$service" "$(echo -e "${GREEN}RUNNING${NC}")"
        else
            printf "  %-30s %s\n" "$service" "$(echo -e "${RED}STOPPED${NC}")"
            ALERTS+=("CRITICAL: Service '$service' is not running")
        fi
    done
    echo ""
}

send_alert() {
    if [[ ${#ALERTS[@]} -eq 0 ]]; then
        return 0
    fi

    local alert_msg
    alert_msg=$(printf '%s\n' "${ALERTS[@]}")

    log "ALERT" "Health check alerts:"
    while IFS= read -r alert; do
        log "ALERT" "  $alert"
    done <<< "$alert_msg"

    if [[ -n "$ALERT_EMAIL" ]] && command -v mail &>/dev/null; then
        echo "$alert_msg" | mail -s "[ALERT] System Health Check - $(hostname)" "$ALERT_EMAIL"
        log "INFO" "Alert email sent to $ALERT_EMAIL"
    fi
}

main() {
    echo "╔══════════════════════════════════════╗"
    echo "║   System Health Check Report         ║"
    printf "║   %-36s ║\n" "$(date '+%Y-%m-%d %H:%M:%S') - $(hostname)"
    echo "╚══════════════════════════════════════╝"
    echo ""

    check_disk  || true
    check_cpu   || true
    check_memory || true
    check_services || true

    if [[ ${#ALERTS[@]} -gt 0 ]]; then
        echo "=== ⚠  Alerts ==="
        for alert in "${ALERTS[@]}"; do
            echo "  $alert"
        done
        echo ""
        send_alert
    else
        echo -e "=== ${GREEN}✓ All systems healthy${NC} ==="
    fi

    log "INFO" "Health check complete. Alerts: ${#ALERTS[@]}"
}

main "$@"
