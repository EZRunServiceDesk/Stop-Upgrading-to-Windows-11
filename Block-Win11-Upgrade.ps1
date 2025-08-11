<#
.SYNOPSIS
    Block Windows 11 upgrade offers/messages on Windows 10.

.DESCRIPTION
    - Pins device to a specific Windows 10 feature update (default: 22H2).
    - Sets Windows Update for Business policy keys to stay on Windows 10.
    - (Optional) Enables legacy "DisableOSUpgrade" policy for belt & suspenders.
    - (Optional) Removes Windows 10/11 Upgrade Assistant components & tasks.
    - (Optional) Uninstalls "Windows PC Health Check" to reduce upgrade nags.
    - Logs actions to C:\Temp\BlockWin11Upgrade.log

.NOTES
    Run as Administrator. Reboot recommended after applying.
#>

#region ===== Configuration (set to $true/$false as needed) =====
$PinFeatureVersion          = $true     # Set TargetReleaseVersion policy
$FeatureUpdateVersion       = '22H2'    # Target Windows 10 release to stay on
$ProductVersion             = 'Windows 10'

$EnableLegacyBlock          = $true     # Set DisableOSUpgrade=1 policy (legacy, harmless on Win10)
$RemoveUpgradeAssistant     = $true     # Remove Update Assistant (folders, tasks, services if present)
$RemovePCHealthCheck        = $false    # Uninstall "Windows PC Health Check" app if installed
$RestartWUService           = $true     # Restart Windows Update service at the end
$VerbosePreference          = 'Continue'
#endregion

#region ===== Setup logging =====
$Log = 'C:\Temp\BlockWin11Upgrade.log'
New-Item -ItemType Directory -Force -Path (Split-Path $Log) | Out-Null
"[$(Get-Date -Format s)] Starting Windows 11 upgrade block..." | Out-File -FilePath $Log -Encoding utf8
function Write-Log { param([string]$m) $stamp = "$(Get-Date -Format s) $m"; $stamp | Tee-Object -FilePath $Log -Append }
#endregion

#region ===== Guard: Only apply on Windows 10 =====
$os = (Get-CimInstance -ClassName Win32_OperatingSystem)
if ($os.Caption -notmatch 'Windows 10') {
    Write-Log "Detected OS: $($os.Caption). This script targets Windows 10. Exiting."
    return
}
Write-Log "Detected OS: $($os.Caption) ($($os.Version)). Proceeding..."
#endregion

#region ===== Helper: Ensure key/value =====
function Set-PolicyValue {
    param(
        [Parameter(Mandatory)] [string]$Hive,  # HKLM or HKCU
        [Parameter(Mandatory)] [string]$Path,
        [Parameter(Mandatory)] [string]$Name,
        [Parameter(Mandatory)] $Value,
        [Microsoft.Win32.RegistryValueKind]$Type = [Microsoft.Win32.RegistryValueKind]::DWord
    )
    $full = "$Hive:\$Path"
    try {
        if (-not (Test-Path $full)) { New-Item -Path $full -Force | Out-Null }
        $existing = (Get-ItemProperty -Path $full -Name $Name -ErrorAction SilentlyContinue).$Name
        if ($null -eq $existing -or "$existing" -ne "$Value") {
            New-ItemProperty -Path $full -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
            Write-Log "Set $full`\$Name = $Value ($Type)"
        } else {
            Write-Log "No change for $full`\$Name (already $Value)"
        }
    } catch {
        Write-Log "ERROR setting $full`\$Name : $($_.Exception.Message)"
    }
}
#endregion

#region ===== 1) Pin to Windows 10 feature version (WUfB) =====
if ($PinFeatureVersion) {
    $wuPol = 'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    Set-PolicyValue -Hive HKLM -Path $wuPol -Name 'TargetReleaseVersion' -Value 1 -Type DWord
    Set-PolicyValue -Hive HKLM -Path $wuPol -Name 'TargetReleaseVersionInfo' -Value $FeatureUpdateVersion -Type String
    Set-PolicyValue -Hive HKLM -Path $wuPol -Name 'ProductVersion' -Value $ProductVersion -Type String
    Write-Log "Pinned device to $ProductVersion $FeatureUpdateVersion."
}
#endregion

#region ===== 2) Legacy policy block (extra safety) =====
if ($EnableLegacyBlock) {
    $wuPol = 'SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    Set-PolicyValue -Hive HKLM -Path $wuPol -Name 'DisableOSUpgrade' -Value 1 -Type DWord
    Write-Log "Applied legacy DisableOSUpgrade=1 policy."
}
#endregion

#region ===== 3) Remove Windows 10/11 Upgrade Assistant bits (optional) =====
if ($RemoveUpgradeAssistant) {
    try {
        # Kill any running assistants
        'Windows10UpgraderApp.exe','Windows10Upgrade.exe','UpdateAssistant.exe','UpdateAssistantCheck.exe','UpdateAssistantUI.exe' |
            ForEach-Object {
                Get-Process $_ -ErrorAction SilentlyContinue | ForEach-Object {
                    Write-Log "Stopping process $($_.Name) (PID $($_.Id))"
                    Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
                }
            }

        # Remove services if they exist
        foreach ($svc in 'UpdateAssistant','Windows10Upgrade') {
            $s = Get-Service -Name $svc -ErrorAction SilentlyContinue
            if ($s) {
                Write-Log "Removing service $svc"
                sc.exe stop $svc | Out-Null
                sc.exe delete $svc | Out-Null
            }
        }

        # Delete scheduled tasks commonly created by the assistant
        $tasks = @(
            '\Microsoft\Windows\UpdateOrchestrator\UpdateAssistant',
            '\Microsoft\Windows\UpdateOrchestrator\UpdateAssistantCalendarRun',
            '\Microsoft\Windows\UpdateOrchestrator\UpdateAssistantWakeupRun',
            '\Microsoft\Windows\WindowsUpdate\Scheduled Start With Network',
            '\Microsoft\Windows\WindowsUpdate\Automatic App Update'
        )
        foreach ($t in $tasks) {
            if (Get-ScheduledTask -TaskPath (Split-Path $t -Parent) -TaskName (Split-Path $t -Leaf) -ErrorAction SilentlyContinue) {
                try {
                    Disable-ScheduledTask -TaskPath (Split-Path $t -Parent) -TaskName (Split-Path $t -Leaf) -ErrorAction SilentlyContinue | Out-Null
                    Unregister-ScheduledTask -TaskPath (Split-Path $t -Parent) -TaskName (Split-Path $t -Leaf) -Confirm:$false -ErrorAction SilentlyContinue
                    Write-Log "Removed scheduled task $t"
                } catch { Write-Log "WARN could not remove task $t : $($_.Exception.Message)" }
            }
        }

        # Remove common folders
        foreach ($p in 'C:\Windows10Upgrade','C:\$Windows.~BT','C:\$Windows.~WS') {
            if (Test-Path $p) {
                try {
                    Write-Log "Deleting folder $p"
                    Takeown.exe /F $p /R /D Y | Out-Null
                    Icacls.exe $p /grant Administrators:F /T /C | Out-Null
                    Remove-Item -Path $p -Recurse -Force -ErrorAction SilentlyContinue
                } catch { Write-Log "WARN could not delete $p : $($_.Exception.Message)" }
            }
        }

        Write-Log "Upgrade Assistant cleanup complete."
    } catch {
        Write-Log "ERROR during Upgrade Assistant cleanup: $($_.Exception.Message)"
    }
}
#endregion

#region ===== 4) Uninstall PC Health Check (optional) =====
if ($RemovePCHealthCheck) {
    try {
        $uninstRoots = @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
        )
        $targets = @('Windows PC Health Check','PC Health Check')
        $found = $false

        foreach ($root in $uninstRoots) {
            Get-ChildItem $root -ErrorAction SilentlyContinue | ForEach-Object {
                $disp = (Get-ItemProperty $_.PsPath -ErrorAction SilentlyContinue).DisplayName
                if ($disp -and ($targets -contains $disp)) {
                    $found = $true
                    $uninst = (Get-ItemProperty $_.PsPath -ErrorAction SilentlyContinue).UninstallString
                    if ($uninst) {
                        Write-Log "Found '$disp' -> $uninst"
                        # Normalize silent switches if MSI
                        if ($uninst -match 'msiexec\.exe') {
                            if ($uninst -notmatch '/qn') { $uninst += ' /qn' }
                            if ($uninst -notmatch '/norestart') { $uninst += ' /norestart' }
                        }
                        Start-Process -FilePath 'cmd.exe' -ArgumentList "/c $uninst" -Wait -WindowStyle Hidden
                        Write-Log "Uninstall command executed for '$disp'."
                    }
                }
            }
        }
        if (-not $found) { Write-Log "PC Health Check not found; skipping." }
    } catch {
        Write-Log "ERROR uninstalling PC Health Check: $($_.Exception.Message)"
    }
}
#endregion

#region ===== 5) Restart Windows Update service (optional) =====
if ($RestartWUService) {
    foreach ($svcName in 'wuauserv','bits') {
        try {
            Write-Log "Restarting service $svcName"
            Stop-Service $svcName -Force -ErrorAction SilentlyContinue
            Start-Service $svcName -ErrorAction SilentlyContinue
        } catch {
            Write-Log "WARN could not restart $svcName : $($_.Exception.Message)"
        }
    }
}
#endregion

Write-Log "Completed. A reboot is recommended to fully suppress any pending upgrade notifications."
