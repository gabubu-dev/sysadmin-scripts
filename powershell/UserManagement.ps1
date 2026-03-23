# UserManagement.ps1 - Windows Active Directory user account management
# Requires: ActiveDirectory module (RSAT or AD DS)
# Run as: Domain Admin or with appropriate delegated rights

#Requires -Modules ActiveDirectory

param(
    [Parameter(Mandatory)]
    [ValidateSet("Create", "Delete", "Disable", "Enable", "Reset", "List")]
    [string]$Action,

    [string]$Username,
    [string]$FullName,
    [string]$Email,
    [string]$Department,
    [string]$OU = "OU=Users,DC=company,DC=local",
    [string]$Group = "Domain Users"
)

$LogFile = "C:\Logs\UserManagement_$(Get-Date -Format 'yyyy-MM-dd').log"

function Write-Log {
    param([string]$Level, [string]$Message)
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $entry = "[$timestamp] [$Level] $Message"
    Add-Content -Path $LogFile -Value $entry -ErrorAction SilentlyContinue
    switch ($Level) {
        "ERROR"   { Write-Host $entry -ForegroundColor Red }
        "WARNING" { Write-Host $entry -ForegroundColor Yellow }
        "INFO"    { Write-Host $entry -ForegroundColor Green }
        default   { Write-Host $entry }
    }
}

function New-ADUserAccount {
    param(
        [string]$Username,
        [string]$FullName,
        [string]$Email,
        [string]$Department,
        [string]$OU
    )

    if (Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue) {
        Write-Log "ERROR" "User '$Username' already exists in Active Directory"
        return
    }

    # Generate secure temporary password
    Add-Type -AssemblyName System.Web
    $TempPassword = [System.Web.Security.Membership]::GeneratePassword(12, 3)
    $SecurePassword = ConvertTo-SecureString $TempPassword -AsPlainText -Force

    $FirstName = $FullName.Split(" ")[0]
    $LastName  = $FullName.Split(" ")[-1]

    $params = @{
        SamAccountName        = $Username
        UserPrincipalName     = "$Username@company.local"
        Name                  = $FullName
        GivenName             = $FirstName
        Surname               = $LastName
        EmailAddress          = $Email
        Department            = $Department
        AccountPassword       = $SecurePassword
        ChangePasswordAtLogon = $true
        Enabled               = $true
        Path                  = $OU
    }

    New-ADUser @params
    Add-ADGroupMember -Identity $Group -Members $Username

    Write-Log "INFO" "Created AD user: $Username | Email: $Email | OU: $OU"

    Write-Host ""
    Write-Host "===========================================" -ForegroundColor Cyan
    Write-Host "  User Created Successfully" -ForegroundColor Green
    Write-Host "===========================================" -ForegroundColor Cyan
    Write-Host "  Username:     $Username"
    Write-Host "  Full Name:    $FullName"
    Write-Host "  Email:        $Email"
    Write-Host "  Temp Password: $TempPassword"
    Write-Host "  (User must change password on first login)"
    Write-Host "===========================================" -ForegroundColor Cyan
}

function Remove-ADUserAccount {
    param([string]$Username)

    $user = Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue
    if (-not $user) {
        Write-Log "ERROR" "User '$Username' not found in Active Directory"
        return
    }

    # Disable before delete (best practice for AD)
    Disable-ADAccount -Identity $Username
    Start-Sleep -Seconds 2
    Remove-ADUser -Identity $Username -Confirm:$false

    Write-Log "INFO" "Deleted AD user: $Username"
    Write-Host "User '$Username' deleted from Active Directory" -ForegroundColor Green
}

function Disable-ADUserAccount {
    param([string]$Username)

    if (-not (Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue)) {
        Write-Log "ERROR" "User '$Username' not found"
        return
    }

    Disable-ADAccount -Identity $Username
    # Set account expiry to now
    Set-ADUser -Identity $Username -AccountExpirationDate (Get-Date)

    Write-Log "INFO" "Disabled AD user: $Username"
    Write-Host "User '$Username' has been disabled" -ForegroundColor Yellow
}

function Enable-ADUserAccount {
    param([string]$Username)

    if (-not (Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue)) {
        Write-Log "ERROR" "User '$Username' not found"
        return
    }

    Enable-ADAccount -Identity $Username
    Set-ADUser -Identity $Username -AccountExpirationDate $null

    Write-Log "INFO" "Enabled AD user: $Username"
    Write-Host "User '$Username' has been re-enabled" -ForegroundColor Green
}

function Reset-ADPassword {
    param([string]$Username)

    if (-not (Get-ADUser -Filter "SamAccountName -eq '$Username'" -ErrorAction SilentlyContinue)) {
        Write-Log "ERROR" "User '$Username' not found"
        return
    }

    Add-Type -AssemblyName System.Web
    $NewPassword = [System.Web.Security.Membership]::GeneratePassword(12, 3)
    $SecurePassword = ConvertTo-SecureString $NewPassword -AsPlainText -Force

    Set-ADAccountPassword -Identity $Username -NewPassword $SecurePassword -Reset
    Set-ADUser -Identity $Username -ChangePasswordAtLogon $true

    Write-Log "INFO" "Password reset for: $Username"

    Write-Host ""
    Write-Host "===========================================" -ForegroundColor Cyan
    Write-Host "  Password Reset" -ForegroundColor Green
    Write-Host "===========================================" -ForegroundColor Cyan
    Write-Host "  Username:     $Username"
    Write-Host "  New Password: $NewPassword"
    Write-Host "  (Must be changed on first login)"
    Write-Host "===========================================" -ForegroundColor Cyan
}

function Get-ADUserList {
    Write-Host "`nActive Directory Users:" -ForegroundColor Cyan
    Write-Host "-------------------------------------------"

    Get-ADUser -Filter * -Properties DisplayName, EmailAddress, Department, Enabled, LastLogonDate |
        Sort-Object SamAccountName |
        Select-Object @{N="Username"; E={$_.SamAccountName}},
                      @{N="Full Name"; E={$_.DisplayName}},
                      @{N="Email"; E={$_.EmailAddress}},
                      @{N="Department"; E={$_.Department}},
                      @{N="Enabled"; E={$_.Enabled}},
                      @{N="Last Logon"; E={$_.LastLogonDate}} |
        Format-Table -AutoSize
}

# --- Main Execution ---
New-Item -ItemType Directory -Force -Path "C:\Logs" | Out-Null
Write-Log "INFO" "UserManagement.ps1 started | Action: $Action"

switch ($Action) {
    "Create"  { New-ADUserAccount -Username $Username -FullName $FullName -Email $Email -Department $Department -OU $OU }
    "Delete"  { Remove-ADUserAccount -Username $Username }
    "Disable" { Disable-ADUserAccount -Username $Username }
    "Enable"  { Enable-ADUserAccount -Username $Username }
    "Reset"   { Reset-ADPassword -Username $Username }
    "List"    { Get-ADUserList }
}

Write-Log "INFO" "UserManagement.ps1 complete"
