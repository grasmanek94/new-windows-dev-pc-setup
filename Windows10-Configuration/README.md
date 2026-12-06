# Reproduce this Windows 10 configuration

This project restores the captured settings from Windows 10 Pro 22H2 x64, build 19045.7846. It includes a read-only source audit, 736 settings with verification rules, and 21 manual checks. It also removes the specified inbox Microsoft apps.

## Run on a fresh target

1. Install Windows 10 Pro 22H2 x64, finish Windows Setup, and install the intended Windows servicing updates. Setup requires the same edition, release, base build, and architecture. It warns if the patch revision differs.
2. Sign in as the account that should receive the user settings. For machine settings, use 64-bit **Windows PowerShell 5.1** elevated. If you have to supply credentials for a different account to elevate, run the machine and profile scopes separately. See [Manual steps](MANUAL-STEPS.md) for prerequisites and post-restart checks.
3. Keep the complete project together in a user-writable folder on the target. Review the [configuration specification](SPECIFICATION.md) and preview the settings. If a fresh installation blocks local scripts, set the current PowerShell session to `RemoteSigned` with `Set-ExecutionPolicy -Scope Process RemoteSigned`, subject to any target administrator policy.

   ```powershell
   .\Setup.ps1 -DryRun | Group-Object Status, Category | Sort-Object Name
   ```

4. Run Setup to apply all categories for the computer and the invoking profile, including the recorded security changes, service and task states, and Windows app removals. The command prints the rollback journal and deployment log paths.

   ```powershell
   .\Setup.ps1 | Format-Table Category, Status, Id -AutoSize
   ```

5. Restart or sign out when the results call for it. Verify from the same user account and elevated for machine-level checks. Supply the setup log to associate failed or skipped attempts with the verification results.

   ```powershell
   .\Verify.ps1 -DeploymentLog '<path printed by Setup>' -ReportPath .\logs\verification.json |
       Group-Object Status
   ```

Use `-DryRun` or `-WhatIf` to preview changes. An explicit `-Apply:$false` also previews for compatibility with existing invocations. Preview creates no journal and makes no configuration changes. Native Windows inventory providers can perform normal diagnostic logging. An elevated preview can read additional providers.

## Install features and language resources

Setup uses the target’s configured Windows servicing source by default. For an offline install, mount the matching Windows 10 Features on Demand media on the target and pass its package folder to Setup. With an explicit source, capability installation uses that folder without contacting Windows Update. [Microsoft Features on Demand guidance](https://learn.microsoft.com/en-us/troubleshoot/windows-client/installing-updates-features-roles/error-0x8024402c-installing-update-feature-on-demand)

```powershell
.\Setup.ps1 -CapabilitySource 'D:\'
```

## Select settings

All categories are selected by default. Use `-Include` to narrow the selection or `-Skip` to omit categories. The default scope covers the computer and the invoking profile. `-Scope Machine` includes the standard local **User** Group Policy, which is an administrator change for this computer. `-Scope CurrentUser` targets the invoking profile and can be repeated for additional accounts.

```powershell
.\Setup.ps1 -Scope Machine -Skip Edge
.\Setup.ps1 -Scope CurrentUser
.\Setup.ps1 -DryRun -Include Services,ScheduledTasks
.\Setup.ps1 -DryRun -Include WindowsApps,WindowsFeatures
.\Setup.ps1 -DryRun -Include Hardware,Power
```

| Risk tag | Settings |
| --- | --- |
| `Security` | Changes to Defender, SmartScreen, Windows account restrictions, older authentication behavior, or sensitive Windows services, tasks and policy settings. The `AuditPolicy` category sets the observed No Auditing state and can reduce event visibility. |
| `SystemChanges` | Windows service startup and scheduled task state. Disabled entries are source observations. Stock defaults and individual intent are unverified. |
| `Components` | Selected optional features and marker-based inbox Appx deprovisioning or current-user removal. Original signed packages and dependencies may be needed for manual recovery. |

Risk tags are included by default. Existing calls can still pass `-OptIn` with specific tags to limit the run to those tags and untagged settings. Windows and hardware prerequisites still apply.

To preview changes to a narrow set of individual entries, copy the manifest, keep those entries in `Settings`, and pass it to `-ManifestPath`. Keep the same IDs to correlate the logs.

## Re-enable Microsoft Defender protections

Run the recovery helper from an elevated 64-bit Windows PowerShell window on the intended PC. It enables real-time monitoring, behavior monitoring, and Defender scanning, and checks their effective state. Add `-QuickScan` to start a quick scan after the protection checks pass. Setup restores the source Defender settings again if run afterward. [Microsoft Defender PowerShell settings](https://learn.microsoft.com/en-us/defender-endpoint/microsoft-defender-antivirus-using-powershell)

```powershell
.\enable_protections.ps1
.\enable_protections.ps1 -QuickScan
```

## Start, taskbar, and wallpaper

Setup clears the machine Start layout lock and its file reference so you can pin, unpin, and rearrange every Start tile. App removal and content delivery settings suppress promoted apps and suggestions. Set your taskbar pins in Windows after signing in. Setup blocks Microsoft Store taskbar pinning. The wallpaper uses a local Windows image. [Windows 10 Start layout behavior](https://learn.microsoft.com/en-us/windows/configuration/start/layout?pivots=windows-10&tabs=intune) · [Taskbar policy behavior](https://learn.microsoft.com/en-us/windows/configuration/taskbar/pinned-apps?pivots=windows-10&tabs=intune)

## Power and wake on different hardware

Setup prefers the Windows High performance plan when the target supports it. Otherwise, it applies the available settings to the active target plan. The portable settings cover idle sleep, display timeouts, AC button actions, wake timers, and relative processor performance limits. Setup turns off hibernation and Fast Startup. If a Modern Standby PC offers a Windows power slider, **Best performance** is the closest manual equivalent to the source plan. The journal records which plan Setup edited. [Microsoft power plans](https://learn.microsoft.com/en-us/windows/win32/power/power-policy-settings) · [Windows 10 power slider](https://learn.microsoft.com/en-us/windows-hardware/customize/desktop/customize-power-slider)

The default setup also checks the target’s Windows-programmable wake devices. It preserves an armed keyboard, or arms one uniquely identifiable keyboard before removing wake permission from independent pointer or network devices. A target without standby reports `NotApplicable`. Ambiguous or shared devices require manual review. Modern Standby and firmware can have additional wake sources. [Microsoft Modern Standby wake sources](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/modern-standby-wake-sources)

Source-specific monitor settings, device restrictions, and hardware power tuning are recorded for reference. The `Hardware` opt-in remains accepted for older custom manifests.

## Restore region, languages, and keyboards

The default setup includes the `Input` category. It configures the Netherlands region, Dutch regional formats, the English (US) system locale and display-language preference, basic typing resources, and the ordered English (US), Dutch (Netherlands), and Polish user languages. It applies the captured profile and sign-in keyboard layouts, both machine-wide key remaps, and UTF-8 for the legacy system code pages.

Use the intended account and an elevated Windows PowerShell 5.1 session on the fresh target.

```powershell
.\Setup.ps1 -DryRun
.\Setup.ps1
# Restart the target, sign in, and open a new elevated Windows PowerShell window.
.\Verify.ps1
```

The regional settings require the English (US) Windows display-language pack, which is already present on an English (US) installation. Missing basic typing capabilities use the target’s configured Windows servicing source. For separate account and administrator credentials, run Setup with `-Scope Machine` as the administrator and `-Scope CurrentUser` while signed in as the intended user.

## Roll back a deployment

```powershell
.\Rollback.ps1 -Backup '<journal folder printed by Setup>'
.\Rollback.ps1 -Backup '<journal folder printed by Setup>' -Apply
```

Each journal entry records the previous target state before the write. Rollback walks the journal in reverse and reports conflicts when the target changed after deployment. Use the same computer and, for profile changes, the same account. Roll back the most recent applicable run first. A failed operation may have created a journal entry. Check the log and journal before deleting either.

The journal restores registry values, local policy records, service startup, task state and other backed-up configuration. It backs up the user language and format settings together, and the system locale and code pages together, before running the native locale setters. Windows can retain empty registry keys created by a run. Reboot or sign out to refresh the affected settings. Removed Appx data and packages, feature dependencies, and some hibernation details can require manual recovery. Target journals hold local rollback data and account bindings. Keep them on the target.

## Evidence and tools

- [Audit report](AUDIT-REPORT.md) records the source evidence, coverage and open limitations.
- [Clean baseline comparison](BASELINE-COMPARISON.md) records the WinRM baseline, the default Setup run, and the post-restart comparison with the local PC.
- [Configuration specification](SPECIFICATION.md) lists the setting values, mechanisms, prerequisites, effects and rollback behavior.
- [Manual steps](MANUAL-STEPS.md) covers target-specific settings and verification.
- [Program impact audit](PROGRAM-IMPACT.md) documents software and third-party integrations separately. The [regional snapshot](audit/region-keyboard.json) provides the Windows settings used by the `Input` deployment.
- [Sanitized source audit](audit/source.json) contains the observations used for the manifest.
- `Audit.ps1` collects another read-only audit. Use an existing workspace folder for the result. To include administrator-only providers on a reference system, run it elevated using the same profile or collect admin and profile snapshots separately. `Compare-Audit.ps1` compares a matching reference capture with the source audit.

The deployment scripts passed Windows PowerShell 5.1 static checks. The online retest resolved 40 of the earlier 46 differences, including all 33 missing Windows capabilities. After the final reboot, 726 of 737 settings met the verification checks. Live rollback remains untested. [Online retest](BASELINE-COMPARISON.md#online-repair-retest)
