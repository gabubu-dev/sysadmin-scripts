#!/usr/bin/env bash
# user_management.sh - Linux user account management (AD-style operations)
# Usage: ./user_management.sh [create|delete|disable|reset|list] [options]

set -euo pipefail

LOG_FILE="/var/log/user_management.log"
DEFAULT_SHELL="/bin/bash"
DEFAULT_GROUP="users"

log() {
    local level="$1"
    shift
    local msg="$*"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $msg" | tee -a "$LOG_FILE" 2>/dev/null || echo "[$timestamp] [$level] $msg"
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        echo "Error: This script must be run as root (sudo)" >&2
        exit 1
    fi
}

create_user() {
    local username="$1"
    local full_name="${2:-}"
    local email="${3:-}"
    local group="${4:-$DEFAULT_GROUP}"

    if id "$username" &>/dev/null; then
        log "ERROR" "User '$username' already exists"
        return 1
    fi

    # Generate secure random password
    local temp_password
    temp_password=$(openssl rand -base64 12)

    # Create user account
    useradd \
        --create-home \
        --shell "$DEFAULT_SHELL" \
        --comment "${full_name:-$username}" \
        --groups "$group" \
        "$username"

    # Set temporary password (must be changed on first login)
    echo "${username}:${temp_password}" | chpasswd
    chage --lastday 0 "$username"  # Force password change

    log "INFO" "Created user: $username | Full name: ${full_name:-N/A} | Email: ${email:-N/A}"
    echo "-------------------------------------------"
    echo "  User Created Successfully"
    echo "-------------------------------------------"
    echo "  Username:     $username"
    echo "  Full Name:    ${full_name:-N/A}"
    echo "  Temp Password: $temp_password"
    echo "  (User must change password on first login)"
    echo "-------------------------------------------"
}

delete_user() {
    local username="$1"
    local archive="${2:-false}"

    if ! id "$username" &>/dev/null; then
        log "ERROR" "User '$username' not found"
        return 1
    fi

    # Archive home directory before deletion
    if [[ "$archive" == "true" ]]; then
        local archive_path="/archive/users/${username}_$(date +%Y%m%d_%H%M%S).tar.gz"
        mkdir -p /archive/users
        tar -czf "$archive_path" -C /home "$username" 2>/dev/null || true
        log "INFO" "Archived home directory to $archive_path"
    fi

    userdel --remove "$username" 2>/dev/null || userdel "$username"
    log "INFO" "Deleted user: $username (archive: $archive)"
    echo "User '$username' deleted successfully"
}

disable_user() {
    local username="$1"

    if ! id "$username" &>/dev/null; then
        log "ERROR" "User '$username' not found"
        return 1
    fi

    # Lock account and expire it
    usermod --lock --expiredate 1 "$username"
    log "INFO" "Disabled user account: $username"
    echo "User '$username' has been disabled"
}

enable_user() {
    local username="$1"

    if ! id "$username" &>/dev/null; then
        log "ERROR" "User '$username' not found"
        return 1
    fi

    usermod --unlock --expiredate "" "$username"
    log "INFO" "Enabled user account: $username"
    echo "User '$username' has been re-enabled"
}

reset_password() {
    local username="$1"

    if ! id "$username" &>/dev/null; then
        log "ERROR" "User '$username' not found"
        return 1
    fi

    local new_password
    new_password=$(openssl rand -base64 12)
    echo "${username}:${new_password}" | chpasswd
    chage --lastday 0 "$username"  # Force change on next login

    log "INFO" "Password reset for: $username"
    echo "-------------------------------------------"
    echo "  Password Reset"
    echo "-------------------------------------------"
    echo "  Username:     $username"
    echo "  New Password: $new_password"
    echo "  (Must be changed on first login)"
    echo "-------------------------------------------"
}

list_users() {
    echo "-------------------------------------------"
    printf "%-20s %-6s %-20s %s\n" "USERNAME" "UID" "GROUP" "STATUS"
    echo "-------------------------------------------"
    while IFS=: read -r username _ uid gid _ home shell; do
        if [[ $uid -ge 1000 && "$shell" != "/usr/sbin/nologin" && "$shell" != "/bin/false" ]]; then
            local group
            group=$(id -gn "$username" 2>/dev/null || echo "N/A")
            local status="active"
            if passwd -S "$username" 2>/dev/null | grep -q " L "; then
                status="locked"
            fi
            printf "%-20s %-6s %-20s %s\n" "$username" "$uid" "$group" "$status"
        fi
    done < /etc/passwd
}

usage() {
    echo "Usage: $0 <command> [options]"
    echo ""
    echo "Commands:"
    echo "  create <username> [full_name] [email] [group]"
    echo "  delete <username> [--archive]"
    echo "  disable <username>"
    echo "  enable <username>"
    echo "  reset <username>"
    echo "  list"
    echo ""
    echo "Examples:"
    echo "  sudo $0 create jsmith 'John Smith' john@company.com"
    echo "  sudo $0 disable jsmith"
    echo "  sudo $0 reset jsmith"
    echo "  sudo $0 delete jsmith --archive"
    echo "  sudo $0 list"
}

main() {
    local command="${1:-}"

    case "$command" in
        create)
            check_root
            create_user "${2:?Username required}" "${3:-}" "${4:-}" "${5:-}"
            ;;
        delete)
            check_root
            local archive="false"
            [[ "${3:-}" == "--archive" ]] && archive="true"
            delete_user "${2:?Username required}" "$archive"
            ;;
        disable)
            check_root
            disable_user "${2:?Username required}"
            ;;
        enable)
            check_root
            enable_user "${2:?Username required}"
            ;;
        reset)
            check_root
            reset_password "${2:?Username required}"
            ;;
        list)
            list_users
            ;;
        *)
            usage
            exit 1
            ;;
    esac
}

main "$@"
