# 🛡 Block Windows 11 Upgrade Message – PowerShell Script

## 📌 Overview
This PowerShell script prevents Windows 10 devices from showing Windows 11 upgrade offers or messages.  
It works by setting Windows Update policies to **pin the device to Windows 10** and optionally removing upgrade-related components such as the **Windows Update Assistant** and **PC Health Check**.

> **Note:** This script is intended for **Windows 10**. It will detect Windows 11 and exit without making changes.

---

## ✨ Features
- **Pin to Windows 10 version** (default: 22H2) via Windows Update for Business policies.
- **Legacy OS upgrade block** using `DisableOSUpgrade` registry key.
- **Remove Upgrade Assistant** files, services, and scheduled tasks.
- **Optional removal of PC Health Check** application.
- Restarts Windows Update services to apply changes immediately.
- Detailed logging to `C:\Temp\BlockWin11Upgrade.log`.

---

## ⚙ Configuration
At the top of the script, you can toggle options by setting them to `$true` or `$false`:

```powershell
$PinFeatureVersion          = $true     # Lock device to specific Windows 10 version
$FeatureUpdateVersion       = '22H2'    # Windows 10 version to stay on
$ProductVersion             = 'Windows 10'

$EnableLegacyBlock          = $true     # Legacy DisableOSUpgrade policy
$RemoveUpgradeAssistant     = $true     # Remove Upgrade Assistant
$RemovePCHealthCheck        = $false    # Uninstall PC Health Check
$RestartWUService           = $true     # Restart Windows Update service
```

📜 Usage
Download the script to your PC.

Open PowerShell as Administrator.

Run:
```powershell
Set-ExecutionPolicy Bypass -Scope Process -Force
.\Block-Win11-Upgrade.ps1
```
📂 Files Created
C:\Temp\BlockWin11Upgrade.log – Detailed log of all actions taken.

🔄 Recommended
Reboot after running the script to ensure upgrade prompts are fully suppressed.

Periodically re-run if Microsoft pushes new upgrade tactics.

📌 Notes
This script does not disable normal Windows 10 updates – security and feature updates within the chosen version will still be delivered.

The TargetReleaseVersion setting is the officially supported method to prevent version upgrades via Group Policy or Intune.

⚠ Disclaimer
Use at your own risk.
This script modifies Windows Update policies and registry settings. Test in a controlled environment before deploying to production.


