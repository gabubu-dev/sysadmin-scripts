# Sysadmin Scripts 🔧

A collection of production-ready Bash and PowerShell automation scripts for common system administration tasks. Designed for Linux/Windows environments with proper error handling, logging, and enterprise patterns.

## Scripts Overview

| Script | Platform | Description |
|--------|----------|-------------|
| `bash/user_management.sh` | Linux | User account CRUD with AD-style patterns |
| `bash/backup.sh` | Linux | Automated backup with rotation and rsync |
| `bash/health_check.sh` | Linux | Disk/CPU/memory/service monitoring with alerts |
| `bash/log_rotation.sh` | Linux | Log compression, rotation, and cleanup |
| `powershell/UserManagement.ps1` | Windows | Active Directory user management |

## Bash Scripts

### User Management (`bash/user_management.sh`)

Linux user account management following Active Directory-style patterns.

```bash
# Create a new user (generates temp password, forces change on login)
sudo ./bash/user_management.sh create jsmith "John Smith" john@company.com

# Disable a user account (lock + expire)
sudo ./bash/user_management.sh disable jsmith

# Re-enable a user account
sudo ./bash/user_management.sh enable jsmith

# Reset password (generates new temp password)
sudo ./bash/user_management.sh reset jsmith

# Delete a user (with home directory archive)
sudo ./bash/user_management.sh delete jsmith --archive

# List all user accounts with status
./bash/user_management.sh list
```

**Features:**
- Generates secure random passwords using OpenSSL
- Forces password change on first login
- Archives home directory before deletion (optional)
- All actions logged to `/var/log/user_management.log`

---

### Backup Automation (`bash/backup.sh`)

Automated backup with configurable retention, compression, and remote sync.

```bash
# Basic backup (uses defaults)
sudo ./bash/backup.sh

# Custom source/destination
BACKUP_SOURCE=/var/www BACKUP_DEST=/mnt/nas/backups ./bash/backup.sh

# With remote rsync sync
BACKUP_SOURCE=/data \
REMOTE_HOST=backup-server.local \
REMOTE_USER=backup \
REMOTE_PATH=/backups \
./bash/backup.sh

# Configure via environment variables
export BACKUP_SOURCE=/home
export BACKUP_DEST=/backup
export RETAIN_DAYS=30
export COMPRESS=true
./bash/backup.sh
```

**Configuration variables:**
| Variable | Default | Description |
|----------|---------|-------------|
| `BACKUP_SOURCE` | `/home` | Directory to back up |
| `BACKUP_DEST` | `/backup` | Backup destination |
| `RETAIN_DAYS` | `30` | Days to keep backups |
| `COMPRESS` | `true` | Enable gzip compression |
| `REMOTE_HOST` | (empty) | Remote host for rsync |

**Cron example (daily at 2am):**
```
0 2 * * * /opt/scripts/backup.sh >> /var/log/backup-cron.log 2>&1
```

---

### System Health Check (`bash/health_check.sh`)

Monitor system resources and services with configurable alerting.

```bash
# Run health check
./bash/health_check.sh

# Monitor specific services
SERVICES="nginx postgresql redis" ./bash/health_check.sh

# Send email alerts
ALERT_EMAIL=admin@company.com SERVICES="ssh nginx mysql" ./bash/health_check.sh
```

**Monitors:**
- **Disk usage** per partition (warn at 80%, critical at 90%)
- **CPU usage** (warn at 80%, critical at 95%)
- **Memory usage** (warn at 85%, critical at 95%)
- **Service status** via systemctl

**Example output:**
```
╔══════════════════════════════════════╗
║   System Health Check Report         ║
║   2024-03-15 09:00:00 - server01     ║
╚══════════════════════════════════════╝

=== Disk Usage ===
  /dev/sda1     /              23%
  /dev/sdb1     /var           67%

=== CPU Usage ===
  CPU Usage:  12%
  Load Avg:   0.45 0.38 0.29 (1/5/15 min)

=== Memory Usage ===
  Memory:     45%  (3686 MB used / 8192 MB total)

=== Service Status ===
  ssh                            RUNNING
  nginx                          RUNNING
```

---

### Log Rotation (`bash/log_rotation.sh`)

Automated log compression and cleanup beyond what logrotate handles.

```bash
# Run with defaults
sudo ./bash/log_rotation.sh

# Custom directories and retention
LOG_DIRS="/var/log/app /opt/myapp/logs" \
RETAIN_DAYS=7 \
MAX_SIZE_MB=50 \
./bash/log_rotation.sh
```

---

## PowerShell Scripts

### Active Directory User Management (`powershell/UserManagement.ps1`)

Requires: RSAT ActiveDirectory module, Domain Admin rights (or delegated OU access)

```powershell
# Create a new AD user
.\UserManagement.ps1 -Action Create -Username jsmith -FullName "John Smith" `
    -Email john.smith@company.com -Department "IT Support"

# Disable an account (e.g., when employee leaves)
.\UserManagement.ps1 -Action Disable -Username jsmith

# Re-enable account
.\UserManagement.ps1 -Action Enable -Username jsmith

# Reset password
.\UserManagement.ps1 -Action Reset -Username jsmith

# Delete account from AD
.\UserManagement.ps1 -Action Delete -Username jsmith

# List all AD users
.\UserManagement.ps1 -Action List
```

**Features:**
- Generates secure passwords meeting complexity requirements
- Forces password change at next logon
- Logs all actions to `C:\Logs\UserManagement_YYYY-MM-DD.log`
- Disables before deleting (AD best practice)
- Configurable OU placement

## Setup

### Linux Scripts

```bash
git clone https://github.com/kevinmenay/sysadmin-scripts.git
cd sysadmin-scripts
chmod +x bash/*.sh
```

### Windows (PowerShell)

```powershell
git clone https://github.com/kevinmenay/sysadmin-scripts.git
cd sysadmin-scripts

# Install RSAT if needed (Windows Server)
Install-WindowsFeature -Name "RSAT-AD-PowerShell" -IncludeManagementTools

# Allow script execution (if needed)
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

## Scheduled Execution (Cron)

```bash
# Daily health check at 6am
0 6 * * * /opt/scripts/health_check.sh 2>&1 | mail -s "Health Report" admin@company.com

# Daily backup at 2am
0 2 * * * BACKUP_SOURCE=/data BACKUP_DEST=/mnt/nas /opt/scripts/backup.sh

# Hourly log rotation check
0 * * * * /opt/scripts/log_rotation.sh

# Weekly user audit
0 8 * * 1 /opt/scripts/user_management.sh list > /var/reports/weekly-users.txt
```

## License

MIT License - See [LICENSE](LICENSE) for details.
