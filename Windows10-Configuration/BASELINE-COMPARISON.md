# Clean Windows baseline comparison

The clean WinRM reference is Windows 10 Pro 22H2 x64, build **19045.7058**. The audited source is Windows 10 Pro 22H2 x64, build **19045.7846**. Edition, release, and architecture match. The machines differ in cumulative updates, hardware, and profile initialization. The reference already had WinRM configured for this comparison. [KB5078885 for 19045.7058](https://support.microsoft.com/en-us/servicing/os/windows-10/2026/03/march-10-2026-kb5078885-os-builds-19045-7058-and-19044-7058) · [KB5131096 for 19045.7846](https://support.microsoft.com/en-us/servicing/os/windows-10/2026/11/kb5131096-windows-10-21h2-22h2-security-update)

The elevated baseline audit read the clean system before deployment. The project was staged in a temporary directory for the baseline audit and Setup preview. The preview used `-DryRun -OptIn All` to evaluate every manifest entry against target prerequisites. The live test and restart are recorded below.

## Online repair retest

After the reference PC gained internet access, the default Setup ran twice with no flags. Between runs, the owner restarted the PC for critical Windows updates. Both Windows Update and component servicing reported no pending reboot before the second run. After that run, the reboot check found that native DISM dependency handling had also enabled the Hyper-V runtime and graphical client. The deployment now checks those companion features and restores their disabled states. The corrected Hyper-V change was applied on the reference PC, followed by another reboot and full verification over WinRM. [Update checkpoint](audit/clean-reference-online-updates-settled.json) · [Final boot evidence](audit/clean-reference-online-final-reboot.json)

| Final post-reboot result | Settings |
| --- | ---: |
| Exact match | 723 |
| Match through effective policy or equivalent inbox wallpaper | 3 |
| Different | 6 |
| Local policy matches, effective policy differs | 4 |
| Unsupported on the test hardware | 1 |
| Total automated checks | 737 |

Of the original 46 differences, 39 now match exactly and the News and interests setting matches through machine policy. All 33 previously missing Features on Demand capabilities are installed, including Dutch and Polish basic typing. Both Update Orchestrator reboot tasks and Schedule Wake To Work are present and disabled. The Hyper-V PowerShell tools and their two containers are enabled. The graphical client, services, hypervisor, and runtime are disabled. The signed-in profile retains the Num Lock value `2`. New Outlook is absent and its Windows Update reinstall block is present. The desktop uses an inbox picture in local picture mode. [Final verification](audit/clean-reference-online-final-verification.json) · [Final diagnostics](audit/clean-reference-online-final-diagnostics.json)

The six original differences that remain are four Windows services whose startup changes Windows denied (`wscsvc`, `WinDefend`, `WdNisSvc`, and `Sense`) and the two critical .NET Framework NGen tasks that Windows re-enabled during restart. The four additional Defender findings are behavior monitoring, download scanning, on-access protection, and scanning when real-time protection is enabled. The local policy records matched. The effective policies differed, and Defender reported Tamper Protection and real-time protection enabled. The hardware wake rule also reported an ambiguous or shared wake device. [Final audit](audit/clean-reference-online-final-audit.json)

The broader comparison against the same source capture recorded 1,731 matching observations and 62 differences, with five areas lacking comparable coverage. It includes Windows observations beyond the deployment manifest and can report a setting through more than one Windows mechanism. [Final source comparison](audit/clean-reference-online-final-differences.json)

The live capability test used Windows Update. Setup also accepts a matching offline Windows 10 Features on Demand package folder through `-CapabilitySource`. The offline argument handoff was checked with a simulated DISM call. Setup ran only on the reference PC. Rollback was left untested. [Offline instructions](README.md#install-features-and-language-resources) · [Sanitized journals](audit/journals/README.md)

## Start pinning repair

The older layout policy prevented Start pinning. The partial layout tested afterward restored **Pin to Start**, but its managed File Explorer tile was still locked. The final targeted Setup run removed the machine layout lock and its file reference. Verify confirmed both effective values were absent, and the owner confirmed the locked group disappeared after signing back in. The staged setup on the test PC and the project manifest both use the same policy changes. [Windows 10 Start layout behavior](https://learn.microsoft.com/en-us/windows/configuration/start/layout?pivots=windows-10&tabs=intune)

## Full-default follow-up

The same reference PC ran Setup with no flags. An expanded run restored the formerly gated settings and the reviewed Settings and shell options. The final default run also removed the verified Win32 OneDrive installation and the additional optional inbox apps. Both runs were launched through WinRM under the test PC’s local account. A fresh Windows boot and the subsequent verification were confirmed over WinRM. The source PC was used for read-only inspection. Rollback remains untested.

| Post-reboot result | Settings |
| --- | ---: |
| Matched | 689 |
| Different | 44 |
| Missing | 2 |
| Not applicable | 1 |
| Total | 736 |

All 89 settings added during the review matched. Of the 288 entries previously gated by opt-in, 246 matched, 40 differed, and 2 were missing. The broader read-only comparison found 1,730 matching audit observations with the local PC, up from 1,597 after the earlier default run. Five comparison areas lacked fresh local administrator coverage.

| Area | Verified after reboot |
| --- | --- |
| App removal | The test profile had no Copilot, Office Hub, OneNote, Skype, Tips, Weather, Feedback Hub, People, Mail and Calendar, or Xbox app. The separate Win32 OneDrive executable and uninstall entry were absent. |
| Start, taskbar, and wallpaper | The interactive Start export contained zero tiles. The captured taskbar showed File Explorer as the only pinned app, with no Store, Mail, Copilot, News and interests, or Windows Security icons visible. The built-in local picture was configured. |
| Settings and Group Policy | Readback matched snap suggestions and joint resizing, shared experiences, the default printer preference, captured typing, search, Narrator and caption settings, activity history, voice activation, background preferences, developer app source, and the Microsoft-account restriction. The lock-screen policy and the reviewed Defender, SmartScreen, biometrics, firewall notification, and update notification policy records also matched. |
| Defender and Windows Security | The Windows Security tray startup entry was absent. The effective Defender values reported real-time protection, behavior monitoring, download scanning and on-access protection off. Windows kept the antivirus service running. The source antivirus service was inactive. |
| Region, keyboards, and UTF-8 | The region, language order, user and welcome-screen layouts, both scan-code remaps, and active UTF-8 code pages matched the source checks. |

The 46 remaining outcomes are listed in the [verification report](audit/clean-reference-final-verification.json). Windows could not retrieve 33 Features on Demand packages on the offline test PC, including Dutch and Polish basic typing. It also rejected four protected service startup changes and one Update Orchestrator task change. Two Hyper-V management features reported a disabled parent dependency. Two critical .NET tasks returned enabled after restart, the current-user Num Lock value reverted, and Windows rejected the per-user taskbar feed write. The machine feed policy matched. The remaining two Update Orchestrator tasks were absent from the test PC. Keyboard-only wake was inapplicable because Windows reported no standby state. [Microsoft explanation of the servicing error](https://learn.microsoft.com/en-us/troubleshoot/windows-client/installing-updates-features-roles/error-0x8024402c-installing-update-feature-on-demand)

Credential-delegation allowlists, device-installation ID lists and their custom messages remain target-specific manual items. The source Start groups contained shortcuts outside the portable Windows configuration. The full Start layout used in this historical run hid all tiles and blocked pinning. A partial layout restored pinning but left its supplied tile locked. Setup now clears both Start layout policy values so all tiles are editable. Set individual taskbar pins in Windows. The wallpaper uses a Windows image available on the target. [Windows 10 Start layouts](https://learn.microsoft.com/en-us/windows/configuration/start/layout?pivots=windows-10&tabs=intune)

The final remote journal is under `%LOCALAPPDATA%\Windows10-Configuration-Full-20261206-4cd76779\backups\20261206T083502Z-b3e1720b` for the test account. The separate [Defender recovery helper](enable_protections.ps1) passed static checks and was not applied during this test.

- [Final Setup results](audit/clean-reference-final-setup.json)
- [Sanitized deployment journals](audit/journals/README.md)
- [Post-reboot verification](audit/clean-reference-final-verification.json)
- [Final local-versus-test comparison](audit/clean-reference-final-differences.json)
- [Test PC boot evidence](audit/clean-reference-final-reboot.json)
- [Effective Defender and app evidence](audit/clean-reference-final-diagnostics.json)
- [Interactive Start evidence](audit/clean-reference-final-shell.json)
- [Interactive taskbar capture](audit/clean-reference-final-taskbar.png)
- [Post-reboot input checks](audit/clean-reference-final-input.json)

## What the comparison found

The original preview covered the previously requested region, languages, welcome-screen and user keyboard layouts, both scan code remaps, and system UTF-8. It projected changes for the regional profile and machine locale settings, and it found the English (US) typing resource already installed. The clean machine’s configured regional format was `en-NL` and its system ANSI code page was `1252`. The source uses `nl-NL` and UTF-8. The clean machine had no machine-wide scan code map.

| Area | Measured difference | Deployment change |
| --- | --- | --- |
| Hibernation | Hibernation and Fast Startup were available on the clean PC even though `HibernateEnabled` was absent. The source has hibernation disabled. | Fixed the state reader to use the Windows power capability API when the explicit value is missing. Setup still uses `powercfg` for the change. [Windows power capability API](https://learn.microsoft.com/en-us/windows/win32/api/powerbase/nf-powerbase-getpwrcapabilities) |
| Sign-in keyboard | The source Windows system-account keyboard indicator value was `2`. The clean reference reported `2147483648`. | Added the captured value to the machine Input scope, with registry backup and rollback. |
| Filter Keys | The captured repeat delay, repeat rate, and acceptance delay were all `0`. The clean profile reported `1000`, `500`, and `1000` respectively. | Added the three per-user accessibility settings to Input. |
| Game DVR | The source full-screen behavior value was `0`. The clean profile used `2`. | Added the captured Windows registry value. Windows and each application determine its effective behavior. |
| AC power buttons | In the High performance plan, the source sets the power and sleep button actions to Do nothing on AC. The reference had other AC actions. The DC indexes agreed. | Added the two AC indexes to the Power category. |
| Firewall notifications | Both machines had Domain, Private, and Public firewalls enabled. The source disabled connection notifications for all three and the reference enabled them. | Added three Security opt-in settings using NetSecurity. Verify checks the active profile against the locally stored preference. [Windows firewall profile options](https://learn.microsoft.com/en-us/powershell/module/netsecurity/set-netfirewallprofile) |
| Optional Windows components | The source had the Windows PowerShell 2.0 engine disabled and additional Windows language resources installed. | Added the explicit engine feature alongside its existing root feature, plus English (UK) basic typing and 24 inbox font resources. These entries require Components opt-in. The engine entry also requires Security opt-in. |

These are 36 added manifest entries plus the hibernation reader fix. The comparison also found an apparent ClearType registry difference, with `1400` on the source and `0` in the clean profile. Microsoft documents `1400` as the effective default contrast. The raw difference alone does not establish a ClearType customization. [Microsoft ClearType contrast reference](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-systemparametersinfow)

## Setup preview before hardware portability changes

| Result | Settings |
| --- | ---: |
| Would change | 466 |
| Already matched | 190 |
| Unsupported on the reference | 5 |
| Failed during preview | 0 |
| Total | 661 |

The corrected hibernation entry and all 36 added entries returned `WouldChange`. The unsupported results were the AC and DC rotational-disk timeout on an SSD-only target, keyboard wake without S3, and two Update Orchestrator tasks absent from the reference. The dry run created no deployment journals. Temporary audit and preview files were removed from the reference after collection.

## Setup preview with target hardware detection

The revised manifest was previewed over WinRM on the same clean PC. It kept the 466 projected changes and moved 14 source-specific or inactive power indexes into the audit reference.

| Result | Settings |
| --- | ---: |
| Would change | 466 |
| Already matched | 178 |
| Not applicable | 1 |
| Unsupported | 2 |
| Failed during preview | 0 |
| Total | 647 |

The reference was using Balanced and also exposed the inbox High performance plan. Setup resolved portable power settings to High performance and projected the plan switch. Both preview and Verify reported keyboard wake as `NotApplicable` because Windows reported no standby state. The two unsupported entries were the absent Update Orchestrator tasks. The preview created no deployment journal and the staging files were removed.

Simulated targets covered a Balanced-only desktop, Modern Standby, independent and shared wake controls, and recovery from an interrupted wake change.

## Live default Setup and restart

The clean PC ran `Setup.ps1` with no arguments under elevated Windows PowerShell 5.1 over WinRM. Windows reported a new boot at 07:32:56 UTC on December 6, 2026. Verify ran over WinRM with the Setup log under the same test account. The local PC was audited read-only and rollback was left untested.

| Default Setup result | Settings | After restart |
| --- | ---: | --- |
| Applied | 274 | 273 matched. The current-user Num Lock value reverted. |
| Already matched | 79 | All 79 still matched. |
| Failed during apply | 5 | All 5 remained different or missing. |
| Not applicable | 1 | No standby state for the keyboard-wake setting. |
| Required an opt-in | 288 | 100 already matched, 156 differed, and 32 were missing. |
| Total | 647 | 452 matched across the full manifest. |

### Options verified on both PCs

| Area | Local PC | Clean PC after the restart |
| --- | --- | --- |
| Region, language and input | Netherlands, Dutch formats, English (US) locale and UI, Western Europe time zone. Language order and keyboard layouts are English (US) with US, Dutch with US-International, and Polish with Polish (Programmers). | All matched, including the welcome-screen layouts. The current-user Num Lock value was `0` versus `2` locally. The welcome-screen Num Lock value was `2` on both. |
| Machine-wide keyboard remaps and UTF-8 | Caps Lock → F13 and keypad Decimal/Delete → Period. Active ANSI and OEM code pages are both 65001. | Both remaps matched in the machine scan-code map. The active ANSI and OEM code pages also returned 65001 after restart. |
| Power and wake | High performance plan, hibernation and Fast Startup off, and S3 sleep available. The fresh local audit found two keyboards and one network adapter armed for wake. | Switched from Balanced to High performance. The power indexes, AC button actions, hibernation, and Fast Startup settings verified. Windows reports that graphics blocks S3, so keyboard-only wake was inapplicable. |
| Hardware | 24 cores and 24 logical processors, four SSDs, and 2560×1440 at 165 Hz. | 4 cores and 8 logical processors, one NVMe SSD, and a reported 1920×1080 mode. |
| Defender and firewall | Defender real-time protection was off. New-connection notifications were off for all firewall profiles. | Defender real-time protection and all firewall profile notifications stayed on. The related changes require Security opt-in. |

The 24 applied Explorer entries, 76 applied Edge entries, and all 11 default Windows Update policy entries also survived the restart. This verification checked configured values and effective registry policy. The actual restart behavior of a later Windows Update and physical keyboard behavior were outside the WinRM checks.

The same fresh local audit matched 1,270 observations against the original clean snapshot and **1,597** against the clean PC after Setup. The remaining post-test comparison had 112 differing observations, 184 reported only locally, 150 reported only on the clean PC, and 46 withheld or unavailable. Five areas lacked comparable coverage because the fresh local audit ran without an elevated token. These counts describe audit observations, which can record one setting through more than one Windows mechanism.

### Default settings still outstanding

| Setting | Evidence |
| --- | --- |
| Dutch and Polish basic typing resources | Both capability writes returned “Access is denied” and both packages remained `NotPresent`. The user and welcome-screen language lists and layouts verified independently. The offline PC needs a compatible servicing source for missing Features on Demand. The exact cause of the access denial was unconfirmed. [Windows 10 Features on Demand](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/features-on-demand-v2--capabilities?view=windows-10) |
| Fixed data drive password policy and disabling the lock screen | Both Local Group Policy writes hit a file-sharing violation (`0x80070020`). Both policy records were absent after the restart. |
| Hide News and interests on the taskbar | The current-user registry write was denied. The clean PC retained `ShellFeedsTaskbarViewMode=0`, while the local PC had `2`. |
| Current-user Num Lock | The value read back as applied during Setup and was `0` after restart. The local value is `2`. |

The remote Setup log and journal are under `%LOCALAPPDATA%\Windows10-Configuration-Test-20261205-30e76931` for the test account. The journal folder is `backups\20261206T073109Z-527139a7`.

## Where coverage is limited

- **Hardware and wake** The reference had NVMe storage, and its graphics configuration blocked standby. The source used S3 and exposed more hidden processor settings. The current manifest applies portable settings to a plan selected on the target and reports keyboard wake as `NotApplicable` when no standby state exists. Disk, device tuning, display mode, and audio endpoint differences remain in the audit for target-specific review.
- **Update servicing** The reference did not expose the `Reboot_AC` or `Reboot_Battery` tasks captured on the source. Setup identifies these as unsupported when absent. Windows Update policy entries remain separate from task availability.
- **Offline capabilities** The reference lacks Dutch and Polish basic typing resources and other source capabilities. The preview identifies the planned changes. Actual installation requires that the target can access the matching Windows Features on Demand payloads. Features such as .NET Framework 3.5 can also require matching servicing media.
- **Patch, provisioning, and profile history** App registrations, provisioned packages, audit records, task status, and some service and firewall rules varied. A missing package or task on these two builds is insufficient evidence of intentional removal. The manifest restores the supported Windows deprovisioning markers and selected recorded states. It excludes third-party integrations and profile-specific association hashes. See the [program impact audit](PROGRAM-IMPACT.md).
- **Other startup differences** The source showed automatic startup for `IKEEXT`, `stisvc`, and `wlidsvc`, while the reference showed manual startup. The audit established the difference but did not determine whether hardware, servicing, or an explicit source change caused it. These entries were left out.
- **Policy scope and protection** Source credential delegation and device installation restrictions contain target-dependent or redacted components. Manual review remains in the manifest. Protected service and scheduled-task changes remained outside the default live run because they require opt-in.
- **Hardware security** The source had an explicit HVCI enable flag and speculative-execution mitigation override values absent from the reference. The 24-core source and 4-core reference have different CPU and driver environments. These settings require manual review of target support and effective security state.
- **Reference setup** The reference’s WinRM configuration included `LocalAccountTokenFilterPolicy=1`. The source lacked that value. It is an artifact of how the reference was prepared and is outside deployment.

## Evidence

The [comparison data](audit/clean-reference-differences.json) has 2,814 rows across registry, local policy, services, tasks, servicing, apps, audit policy, firewall, privacy, locale, sounds, and power. It records 1,917 matches, 286 differing rows, 450 entries reported only on the source, 115 reported only on the reference, and 46 withheld or unavailable rows. The comparison counts observations, including settings that appear through more than one mechanism. They do not measure the number of deliberate customizations.

- [Clean reference audit](audit/clean-reference.json)
- [Pre-deployment preview for the earlier manifest](audit/clean-reference-preview.json)
- [Live default Setup log](audit/clean-reference-live-setup.json)
- [Post-restart verification](audit/clean-reference-live-verification.json)
- [Post-restart local-versus-clean options](audit/clean-reference-live-differences.json)
- [Fresh local audit](audit/local-live-comparison.json) and [post-restart clean audit](audit/clean-reference-live-audit.json)
- [Local input checks](audit/local-live-input.json) and [post-restart clean input checks](audit/clean-reference-live-input.json)
- [Clean PC reboot timestamps](audit/clean-reference-live-reboot.json) and [readback for failed entries](audit/clean-reference-live-diagnostics.json)
- [Regional source evidence](audit/region-keyboard.json)
- [Configuration specification](SPECIFICATION.md)

## Settings that required opt-in in the live test

These are the 288 entries that returned `OptInRequired` when Setup ran with no arguments. After reboot, 100 already matched the requested state, 156 differed, and 32 were missing. Each row shows the manifest’s requested value and the flags required together. [Manifest](configuration.json) · [Setup log](audit/clean-reference-live-setup.json) · [Post-restart verification](audit/clean-reference-live-verification.json)

### Scheduled tasks (68)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Match disabled state for .NET Framework NGEN v4.0.30319 64 Critical<br>`task.-microsoft-windows-.net-framework-.net-framework-ngen-v4.0.30319-64-critical` | `\Microsoft\Windows\.NET Framework\.NET Framework NGEN v4.0.30319 64 Critical` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for .NET Framework NGEN v4.0.30319 Critical<br>`task.-microsoft-windows-.net-framework-.net-framework-ngen-v4.0.30319-critical` | `\Microsoft\Windows\.NET Framework\.NET Framework NGEN v4.0.30319 Critical` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for AD RMS Rights Policy Template Management (Automated)<br>`task.-microsoft-windows-active-directory-rights-management-services-client-ad-rms-rights-policy-template-management-automated` | `\Microsoft\Windows\Active Directory Rights Management Services Client\AD RMS Rights Policy Template Management (Automated)` | `false` | `SystemChanges` | Matched |
| Match disabled state for AD RMS Rights Policy Template Management (Manual)<br>`task.-microsoft-windows-active-directory-rights-management-services-client-ad-rms-rights-policy-template-management-manual` | `\Microsoft\Windows\Active Directory Rights Management Services Client\AD RMS Rights Policy Template Management (Manual)` | `false` | `SystemChanges` | Different |
| Match disabled state for PolicyConverter<br>`task.-microsoft-windows-appid-policyconverter` | `\Microsoft\Windows\AppID\PolicyConverter` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for VerifiedPublisherCertStoreCheck<br>`task.-microsoft-windows-appid-verifiedpublishercertstorecheck` | `\Microsoft\Windows\AppID\VerifiedPublisherCertStoreCheck` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for Microsoft Compatibility Appraiser<br>`task.-microsoft-windows-application-experience-microsoft-compatibility-appraiser` | `\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser` | `false` | `SystemChanges` | Different |
| Match disabled state for ProgramDataUpdater<br>`task.-microsoft-windows-application-experience-programdataupdater` | `\Microsoft\Windows\Application Experience\ProgramDataUpdater` | `false` | `SystemChanges` | Different |
| Match disabled state for StartupAppTask<br>`task.-microsoft-windows-application-experience-startupapptask` | `\Microsoft\Windows\Application Experience\StartupAppTask` | `false` | `SystemChanges` | Different |
| Match disabled state for Pre-staged app cleanup<br>`task.-microsoft-windows-appxdeploymentclient-pre-staged-app-cleanup` | `\Microsoft\Windows\AppxDeploymentClient\Pre-staged app cleanup` | `false` | `SystemChanges` | Different |
| Match disabled state for Proxy<br>`task.-microsoft-windows-autochk-proxy` | `\Microsoft\Windows\Autochk\Proxy` | `false` | `SystemChanges` | Different |
| Match disabled state for LicenseImdsIntegration<br>`task.-microsoft-windows-clip-licenseimdsintegration` | `\Microsoft\Windows\Clip\LicenseImdsIntegration` | `false` | `SystemChanges` | Matched |
| Match disabled state for Consolidator<br>`task.-microsoft-windows-customer-experience-improvement-program-consolidator` | `\Microsoft\Windows\Customer Experience Improvement Program\Consolidator` | `false` | `SystemChanges` | Different |
| Match disabled state for UsbCeip<br>`task.-microsoft-windows-customer-experience-improvement-program-usbceip` | `\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip` | `false` | `SystemChanges` | Different |
| Match disabled state for Device<br>`task.-microsoft-windows-device-information-device` | `\Microsoft\Windows\Device Information\Device` | `false` | `SystemChanges` | Different |
| Match disabled state for Device User<br>`task.-microsoft-windows-device-information-device-user` | `\Microsoft\Windows\Device Information\Device User` | `false` | `SystemChanges` | Different |
| Match disabled state for RecommendedTroubleshootingScanner<br>`task.-microsoft-windows-diagnosis-recommendedtroubleshootingscanner` | `\Microsoft\Windows\Diagnosis\RecommendedTroubleshootingScanner` | `false` | `SystemChanges` | Different |
| Match disabled state for Microsoft-Windows-DiskDiagnosticDataCollector<br>`task.-microsoft-windows-diskdiagnostic-microsoft-windows-diskdiagnosticdatacollector` | `\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticDataCollector` | `false` | `SystemChanges` | Different |
| Match disabled state for Microsoft-Windows-DiskDiagnosticResolver<br>`task.-microsoft-windows-diskdiagnostic-microsoft-windows-diskdiagnosticresolver` | `\Microsoft\Windows\DiskDiagnostic\Microsoft-Windows-DiskDiagnosticResolver` | `false` | `SystemChanges` | Matched |
| Match disabled state for Property Definition Sync<br>`task.-microsoft-windows-file-classification-infrastructure-property-definition-sync` | `\Microsoft\Windows\File Classification Infrastructure\Property Definition Sync` | `false` | `SystemChanges` | Matched |
| Match disabled state for WakeUpAndContinueUpdates<br>`task.-microsoft-windows-installservice-wakeupandcontinueupdates` | `\Microsoft\Windows\InstallService\WakeUpAndContinueUpdates` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for WakeUpAndScanForUpdates<br>`task.-microsoft-windows-installservice-wakeupandscanforupdates` | `\Microsoft\Windows\InstallService\WakeUpAndScanForUpdates` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for Notifications<br>`task.-microsoft-windows-location-notifications` | `\Microsoft\Windows\Location\Notifications` | `false` | `SystemChanges` | Different |
| Match disabled state for WindowsActionDialog<br>`task.-microsoft-windows-location-windowsactiondialog` | `\Microsoft\Windows\Location\WindowsActionDialog` | `false` | `SystemChanges` | Different |
| Match disabled state for WinSAT<br>`task.-microsoft-windows-maintenance-winsat` | `\Microsoft\Windows\Maintenance\WinSAT` | `false` | `SystemChanges` | Different |
| Match disabled state for MapsToastTask<br>`task.-microsoft-windows-maps-mapstoasttask` | `\Microsoft\Windows\Maps\MapsToastTask` | `false` | `SystemChanges` | Different |
| Match disabled state for MapsUpdateTask<br>`task.-microsoft-windows-maps-mapsupdatetask` | `\Microsoft\Windows\Maps\MapsUpdateTask` | `false` | `SystemChanges` | Matched |
| Match disabled state for RunFullMemoryDiagnostic<br>`task.-microsoft-windows-memorydiagnostic-runfullmemorydiagnostic` | `\Microsoft\Windows\MemoryDiagnostic\RunFullMemoryDiagnostic` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for MNO Metadata Parser<br>`task.-microsoft-windows-mobile-broadband-accounts-mno-metadata-parser` | `\Microsoft\Windows\Mobile Broadband Accounts\MNO Metadata Parser` | `false` | `SystemChanges` | Different |
| Match disabled state for Background Synchronization<br>`task.-microsoft-windows-offline-files-background-synchronization` | `\Microsoft\Windows\Offline Files\Background Synchronization` | `false` | `SystemChanges` | Matched |
| Match disabled state for Logon Synchronization<br>`task.-microsoft-windows-offline-files-logon-synchronization` | `\Microsoft\Windows\Offline Files\Logon Synchronization` | `false` | `SystemChanges` | Matched |
| Match disabled state for AnalyzeSystem<br>`task.-microsoft-windows-power-efficiency-diagnostics-analyzesystem` | `\Microsoft\Windows\Power Efficiency Diagnostics\AnalyzeSystem` | `false` | `SystemChanges` | Different |
| Match disabled state for EduPrintProv<br>`task.-microsoft-windows-printing-eduprintprov` | `\Microsoft\Windows\Printing\EduPrintProv` | `false` | `SystemChanges` | Different |
| Match disabled state for VerifyWinRE<br>`task.-microsoft-windows-recoveryenvironment-verifywinre` | `\Microsoft\Windows\RecoveryEnvironment\VerifyWinRE` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for Account Cleanup<br>`task.-microsoft-windows-sharedpc-account-cleanup` | `\Microsoft\Windows\SharedPC\Account Cleanup` | `false` | `SystemChanges` | Matched |
| Match disabled state for FamilySafetyMonitor<br>`task.-microsoft-windows-shell-familysafetymonitor` | `\Microsoft\Windows\Shell\FamilySafetyMonitor` | `false` | `SystemChanges` | Different |
| Match disabled state for FamilySafetyRefreshTask<br>`task.-microsoft-windows-shell-familysafetyrefreshtask` | `\Microsoft\Windows\Shell\FamilySafetyRefreshTask` | `false` | `SystemChanges` | Different |
| Match disabled state for SvcRestartTaskLogon<br>`task.-microsoft-windows-softwareprotectionplatform-svcrestarttasklogon` | `\Microsoft\Windows\SoftwareProtectionPlatform\SvcRestartTaskLogon` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for Storage Tiers Optimization<br>`task.-microsoft-windows-storage-tiers-management-storage-tiers-optimization` | `\Microsoft\Windows\Storage Tiers Management\Storage Tiers Optimization` | `false` | `SystemChanges` | Matched |
| Match disabled state for LicenseAcquisition<br>`task.-microsoft-windows-subscription-licenseacquisition` | `\Microsoft\Windows\Subscription\LicenseAcquisition` | `false` | `SystemChanges` | Matched |
| Match disabled state for HybridDriveCachePrepopulate<br>`task.-microsoft-windows-sysmain-hybriddrivecacheprepopulate` | `\Microsoft\Windows\Sysmain\HybridDriveCachePrepopulate` | `false` | `SystemChanges` | Matched |
| Match disabled state for HybridDriveCacheRebalance<br>`task.-microsoft-windows-sysmain-hybriddrivecacherebalance` | `\Microsoft\Windows\Sysmain\HybridDriveCacheRebalance` | `false` | `SystemChanges` | Matched |
| Match disabled state for SR<br>`task.-microsoft-windows-systemrestore-sr` | `\Microsoft\Windows\SystemRestore\SR` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for RunUpdateNotificationMgr<br>`task.-microsoft-windows-unp-runupdatenotificationmgr` | `\Microsoft\Windows\UNP\RunUpdateNotificationMgr` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for Windows Defender Scheduled Scan<br>`task.-microsoft-windows-windows-defender-windows-defender-scheduled-scan` | `\Microsoft\Windows\Windows Defender\Windows Defender Scheduled Scan` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for Windows Defender Verification<br>`task.-microsoft-windows-windows-defender-windows-defender-verification` | `\Microsoft\Windows\Windows Defender\Windows Defender Verification` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for UpdateLibrary<br>`task.-microsoft-windows-windows-media-sharing-updatelibrary` | `\Microsoft\Windows\Windows Media Sharing\UpdateLibrary` | `false` | `SystemChanges` | Different |
| Match disabled state for Calibration Loader<br>`task.-microsoft-windows-windowscolorsystem-calibration-loader` | `\Microsoft\Windows\WindowsColorSystem\Calibration Loader` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for Automatic-Device-Join<br>`task.-microsoft-windows-workplace-join-automatic-device-join` | `\Microsoft\Windows\Workplace Join\Automatic-Device-Join` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for Device-Sync<br>`task.-microsoft-windows-workplace-join-device-sync` | `\Microsoft\Windows\Workplace Join\Device-Sync` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for Recovery-Check<br>`task.-microsoft-windows-workplace-join-recovery-check` | `\Microsoft\Windows\Workplace Join\Recovery-Check` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for DetectHardwareChange<br>`task.-microsoft-windows-management-autopilot-detecthardwarechange` | `\Microsoft\Windows\Management\Autopilot\DetectHardwareChange` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for RemediateHardwareChange<br>`task.-microsoft-windows-management-autopilot-remediatehardwarechange` | `\Microsoft\Windows\Management\Autopilot\RemediateHardwareChange` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for Retry<br>`task.-microsoft-windows-management-provisioning-retry` | `\Microsoft\Windows\Management\Provisioning\Retry` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for RunOnReboot<br>`task.-microsoft-windows-management-provisioning-runonreboot` | `\Microsoft\Windows\Management\Provisioning\RunOnReboot` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for EDP Policy Manager<br>`task.-microsoft-windows-appid-edp-policy-manager` | `\Microsoft\Windows\AppID\EDP Policy Manager` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for License Validation<br>`task.-microsoft-windows-clip-license-validation` | `\Microsoft\Windows\Clip\License Validation` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for RegisterDeviceLocationRightsChange<br>`task.-microsoft-windows-devicedirectoryclient-registerdevicelocationrightschange` | `\Microsoft\Windows\DeviceDirectoryClient\RegisterDeviceLocationRightsChange` | `false` | `SystemChanges` | Matched |
| Match disabled state for RegisterDevicePeriodic24<br>`task.-microsoft-windows-devicedirectoryclient-registerdeviceperiodic24` | `\Microsoft\Windows\DeviceDirectoryClient\RegisterDevicePeriodic24` | `false` | `SystemChanges` | Matched |
| Match disabled state for Uninstallation<br>`task.-microsoft-windows-languagecomponentsinstaller-uninstallation` | `\Microsoft\Windows\LanguageComponentsInstaller\Uninstallation` | `false` | `SystemChanges` | Different |
| Match disabled state for MobilityManager<br>`task.-microsoft-windows-ras-mobilitymanager` | `\Microsoft\Windows\Ras\MobilityManager` | `false` | `SystemChanges` | Different |
| Match disabled state for SvcRestartTaskNetwork<br>`task.-microsoft-windows-softwareprotectionplatform-svcrestarttasknetwork` | `\Microsoft\Windows\SoftwareProtectionPlatform\SvcRestartTaskNetwork` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for Reboot_AC<br>`task.-microsoft-windows-updateorchestrator-reboot_ac` | `\Microsoft\Windows\UpdateOrchestrator\Reboot_AC` | `false` | `SystemChanges` + `Security` | Missing |
| Match disabled state for Reboot_Battery<br>`task.-microsoft-windows-updateorchestrator-reboot_battery` | `\Microsoft\Windows\UpdateOrchestrator\Reboot_Battery` | `false` | `SystemChanges` + `Security` | Missing |
| Match disabled state for Schedule Maintenance Work<br>`task.-microsoft-windows-updateorchestrator-schedule-maintenance-work` | `\Microsoft\Windows\UpdateOrchestrator\Schedule Maintenance Work` | `false` | `SystemChanges` + `Security` | Matched |
| Match disabled state for Schedule Wake To Work<br>`task.-microsoft-windows-updateorchestrator-schedule-wake-to-work` | `\Microsoft\Windows\UpdateOrchestrator\Schedule Wake To Work` | `false` | `SystemChanges` + `Security` | Different |
| Match disabled state for HiveUploadTask<br>`task.-microsoft-windows-user-profile-service-hiveuploadtask` | `\Microsoft\Windows\User Profile Service\HiveUploadTask` | `false` | `SystemChanges` | Matched |
| Match disabled state for WIM-Hash-Validation<br>`task.-microsoft-windows-wof-wim-hash-validation` | `\Microsoft\Windows\WOF\WIM-Hash-Validation` | `false` | `SystemChanges` + `Security` | Different |

### Advanced audit policy (60)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Match effective audit state for Security System Extension (No Auditing)<br>`audit.-0cce9211-69ae-11d9-bed3-505054503030` | `{0CCE9211-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for System Integrity (No Auditing)<br>`audit.-0cce9212-69ae-11d9-bed3-505054503030` | `{0CCE9212-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for IPsec Driver (No Auditing)<br>`audit.-0cce9213-69ae-11d9-bed3-505054503030` | `{0CCE9213-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Other System Events (No Auditing)<br>`audit.-0cce9214-69ae-11d9-bed3-505054503030` | `{0CCE9214-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Security State Change (No Auditing)<br>`audit.-0cce9210-69ae-11d9-bed3-505054503030` | `{0CCE9210-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Logon (No Auditing)<br>`audit.-0cce9215-69ae-11d9-bed3-505054503030` | `{0CCE9215-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Logoff (No Auditing)<br>`audit.-0cce9216-69ae-11d9-bed3-505054503030` | `{0CCE9216-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Account Lockout (No Auditing)<br>`audit.-0cce9217-69ae-11d9-bed3-505054503030` | `{0CCE9217-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for IPsec Main Mode (No Auditing)<br>`audit.-0cce9218-69ae-11d9-bed3-505054503030` | `{0CCE9218-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for IPsec Quick Mode (No Auditing)<br>`audit.-0cce9219-69ae-11d9-bed3-505054503030` | `{0CCE9219-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for IPsec Extended Mode (No Auditing)<br>`audit.-0cce921a-69ae-11d9-bed3-505054503030` | `{0CCE921A-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Special Logon (No Auditing)<br>`audit.-0cce921b-69ae-11d9-bed3-505054503030` | `{0CCE921B-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Other Logon/Logoff Events (No Auditing)<br>`audit.-0cce921c-69ae-11d9-bed3-505054503030` | `{0CCE921C-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Network Policy Server (No Auditing)<br>`audit.-0cce9243-69ae-11d9-bed3-505054503030` | `{0CCE9243-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for User / Device Claims (No Auditing)<br>`audit.-0cce9247-69ae-11d9-bed3-505054503030` | `{0CCE9247-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Group Membership (No Auditing)<br>`audit.-0cce9249-69ae-11d9-bed3-505054503030` | `{0CCE9249-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Access Rights (No Auditing)<br>`audit.-0cce924b-69ae-11d9-bed3-505054503030` | `{0CCE924B-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for File System (No Auditing)<br>`audit.-0cce921d-69ae-11d9-bed3-505054503030` | `{0CCE921D-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Registry (No Auditing)<br>`audit.-0cce921e-69ae-11d9-bed3-505054503030` | `{0CCE921E-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Kernel Object (No Auditing)<br>`audit.-0cce921f-69ae-11d9-bed3-505054503030` | `{0CCE921F-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for SAM (No Auditing)<br>`audit.-0cce9220-69ae-11d9-bed3-505054503030` | `{0CCE9220-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Certification Services (No Auditing)<br>`audit.-0cce9221-69ae-11d9-bed3-505054503030` | `{0CCE9221-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Application Generated (No Auditing)<br>`audit.-0cce9222-69ae-11d9-bed3-505054503030` | `{0CCE9222-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Handle Manipulation (No Auditing)<br>`audit.-0cce9223-69ae-11d9-bed3-505054503030` | `{0CCE9223-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for File Share (No Auditing)<br>`audit.-0cce9224-69ae-11d9-bed3-505054503030` | `{0CCE9224-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Filtering Platform Packet Drop (No Auditing)<br>`audit.-0cce9225-69ae-11d9-bed3-505054503030` | `{0CCE9225-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Filtering Platform Connection (No Auditing)<br>`audit.-0cce9226-69ae-11d9-bed3-505054503030` | `{0CCE9226-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Other Object Access Events (No Auditing)<br>`audit.-0cce9227-69ae-11d9-bed3-505054503030` | `{0CCE9227-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Detailed File Share (No Auditing)<br>`audit.-0cce9244-69ae-11d9-bed3-505054503030` | `{0CCE9244-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Removable Storage (No Auditing)<br>`audit.-0cce9245-69ae-11d9-bed3-505054503030` | `{0CCE9245-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Central Policy Staging (No Auditing)<br>`audit.-0cce9246-69ae-11d9-bed3-505054503030` | `{0CCE9246-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Non Sensitive Privilege Use (No Auditing)<br>`audit.-0cce9229-69ae-11d9-bed3-505054503030` | `{0CCE9229-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Other Privilege Use Events (No Auditing)<br>`audit.-0cce922a-69ae-11d9-bed3-505054503030` | `{0CCE922A-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Sensitive Privilege Use (No Auditing)<br>`audit.-0cce9228-69ae-11d9-bed3-505054503030` | `{0CCE9228-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Process Creation (No Auditing)<br>`audit.-0cce922b-69ae-11d9-bed3-505054503030` | `{0CCE922B-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Process Termination (No Auditing)<br>`audit.-0cce922c-69ae-11d9-bed3-505054503030` | `{0CCE922C-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for DPAPI Activity (No Auditing)<br>`audit.-0cce922d-69ae-11d9-bed3-505054503030` | `{0CCE922D-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for RPC Events (No Auditing)<br>`audit.-0cce922e-69ae-11d9-bed3-505054503030` | `{0CCE922E-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Plug and Play Events (No Auditing)<br>`audit.-0cce9248-69ae-11d9-bed3-505054503030` | `{0CCE9248-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Token Right Adjusted Events (No Auditing)<br>`audit.-0cce924a-69ae-11d9-bed3-505054503030` | `{0CCE924A-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Audit Policy Change (No Auditing)<br>`audit.-0cce922f-69ae-11d9-bed3-505054503030` | `{0CCE922F-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Authentication Policy Change (No Auditing)<br>`audit.-0cce9230-69ae-11d9-bed3-505054503030` | `{0CCE9230-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Authorization Policy Change (No Auditing)<br>`audit.-0cce9231-69ae-11d9-bed3-505054503030` | `{0CCE9231-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for MPSSVC Rule-Level Policy Change (No Auditing)<br>`audit.-0cce9232-69ae-11d9-bed3-505054503030` | `{0CCE9232-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Filtering Platform Policy Change (No Auditing)<br>`audit.-0cce9233-69ae-11d9-bed3-505054503030` | `{0CCE9233-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Other Policy Change Events (No Auditing)<br>`audit.-0cce9234-69ae-11d9-bed3-505054503030` | `{0CCE9234-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Computer Account Management (No Auditing)<br>`audit.-0cce9236-69ae-11d9-bed3-505054503030` | `{0CCE9236-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Security Group Management (No Auditing)<br>`audit.-0cce9237-69ae-11d9-bed3-505054503030` | `{0CCE9237-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Distribution Group Management (No Auditing)<br>`audit.-0cce9238-69ae-11d9-bed3-505054503030` | `{0CCE9238-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Application Group Management (No Auditing)<br>`audit.-0cce9239-69ae-11d9-bed3-505054503030` | `{0CCE9239-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Other Account Management Events (No Auditing)<br>`audit.-0cce923a-69ae-11d9-bed3-505054503030` | `{0CCE923A-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for User Account Management (No Auditing)<br>`audit.-0cce9235-69ae-11d9-bed3-505054503030` | `{0CCE9235-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Different |
| Match effective audit state for Directory Service Access (No Auditing)<br>`audit.-0cce923b-69ae-11d9-bed3-505054503030` | `{0CCE923B-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Directory Service Changes (No Auditing)<br>`audit.-0cce923c-69ae-11d9-bed3-505054503030` | `{0CCE923C-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Directory Service Replication (No Auditing)<br>`audit.-0cce923d-69ae-11d9-bed3-505054503030` | `{0CCE923D-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Detailed Directory Service Replication (No Auditing)<br>`audit.-0cce923e-69ae-11d9-bed3-505054503030` | `{0CCE923E-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Kerberos Service Ticket Operations (No Auditing)<br>`audit.-0cce9240-69ae-11d9-bed3-505054503030` | `{0CCE9240-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Other Account Logon Events (No Auditing)<br>`audit.-0cce9241-69ae-11d9-bed3-505054503030` | `{0CCE9241-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Kerberos Authentication Service (No Auditing)<br>`audit.-0cce9242-69ae-11d9-bed3-505054503030` | `{0CCE9242-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |
| Match effective audit state for Credential Validation (No Auditing)<br>`audit.-0cce923f-69ae-11d9-bed3-505054503030` | `{0CCE923F-69AE-11D9-BED3-505054503030}` | `0` | `Security` | Matched |

### Windows features and capabilities (50)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Match installed state for Language.Basic<br>`capability.language.basic-ja-jp-0.0.1.0` | `Language.Basic~~~ja-JP~0.0.1.0` | `"Installed"` | `Components` | Different |
| Match installed state for Language.Handwriting<br>`capability.language.handwriting-nl-nl-0.0.1.0` | `Language.Handwriting~~~nl-NL~0.0.1.0` | `"Installed"` | `Components` | Different |
| Match installed state for Language.OCR<br>`capability.language.ocr-en-gb-0.0.1.0` | `Language.OCR~~~en-GB~0.0.1.0` | `"Installed"` | `Components` | Different |
| Match installed state for Language.OCR<br>`capability.language.ocr-en-us-0.0.1.0` | `Language.OCR~~~en-US~0.0.1.0` | `"Installed"` | `Components` | Matched |
| Match installed state for Language.OCR<br>`capability.language.ocr-nl-nl-0.0.1.0` | `Language.OCR~~~nl-NL~0.0.1.0` | `"Installed"` | `Components` | Different |
| Match installed state for Language.OCR<br>`capability.language.ocr-pl-pl-0.0.1.0` | `Language.OCR~~~pl-PL~0.0.1.0` | `"Installed"` | `Components` | Different |
| Match installed state for MathRecognizer<br>`capability.mathrecognizer-0.0.1.0` | `MathRecognizer~~~~0.0.1.0` | `"Installed"` | `Components` | Matched |
| Match installed state for OpenSSH.Client<br>`capability.openssh.client-0.0.1.0` | `OpenSSH.Client~~~~0.0.1.0` | `"Installed"` | `Components` | Matched |
| Match notpresent state for OpenSSH.Server<br>`capability.openssh.server-0.0.1.0` | `OpenSSH.Server~~~~0.0.1.0` | `"NotPresent"` | `Components` + `Security` | Matched |
| Match installed state for Print.Management.Console<br>`capability.print.management.console-0.0.1.0` | `Print.Management.Console~~~~0.0.1.0` | `"Installed"` | `Components` | Matched |
| Match installed state for Tools.Graphics.DirectX<br>`capability.tools.graphics.directx-0.0.1.0` | `Tools.Graphics.DirectX~~~~0.0.1.0` | `"Installed"` | `Components` | Different |
| Match enabled state for LegacyComponents<br>`feature.legacycomponents` | `LegacyComponents` | `"Enabled"` | `Components` + `Security` | Different |
| Match enabled state for DirectPlay<br>`feature.directplay` | `DirectPlay` | `"Enabled"` | `Components` + `Security` | Different |
| Match enabled state for NetFx3<br>`feature.netfx3` | `NetFx3` | `"Enabled"` | `Components` | Matched |
| Match enabled state for TelnetClient<br>`feature.telnetclient` | `TelnetClient` | `"Enabled"` | `Components` + `Security` | Different |
| Match enabled state for Microsoft-Windows-Subsystem-Linux<br>`feature.microsoft-windows-subsystem-linux` | `Microsoft-Windows-Subsystem-Linux` | `"Enabled"` | `Components` | Different |
| Match enabled state for HypervisorPlatform<br>`feature.hypervisorplatform` | `HypervisorPlatform` | `"Enabled"` | `Components` | Different |
| Match enabled state for VirtualMachinePlatform<br>`feature.virtualmachineplatform` | `VirtualMachinePlatform` | `"Enabled"` | `Components` | Different |
| Match enabled state for Microsoft-Hyper-V-Tools-All<br>`feature.microsoft-hyper-v-tools-all` | `Microsoft-Hyper-V-Tools-All` | `"Enabled"` | `Components` | Different |
| Match enabled state for Microsoft-Hyper-V-Management-PowerShell<br>`feature.microsoft-hyper-v-management-powershell` | `Microsoft-Hyper-V-Management-PowerShell` | `"Enabled"` | `Components` | Different |
| Match disabled state for Printing-XPSServices-Features<br>`feature.printing-xpsservices-features` | `Printing-XPSServices-Features` | `"Disabled"` | `Components` | Different |
| Match disabled state for WorkFolders-Client<br>`feature.workfolders-client` | `WorkFolders-Client` | `"Disabled"` | `Components` | Different |
| Match disabled state for SMB1Protocol<br>`feature.smb1protocol` | `SMB1Protocol` | `"Disabled"` | `Components` + `Security` | Matched |
| Match disabled state for the Windows PowerShell 2.0 engine<br>`feature.microsoftwindowspowershellv2` | `MicrosoftWindowsPowerShellV2` | `"Disabled"` | `Components` + `Security` | Different |
| Match disabled state for MicrosoftWindowsPowerShellV2Root<br>`feature.microsoftwindowspowershellv2root` | `MicrosoftWindowsPowerShellV2Root` | `"Disabled"` | `Components` + `Security` | Different |
| Restore the captured English (UK) basic typing resource<br>`capability.language.basic-en-gb-0.0.1.0` | `Language.Basic~~~en-GB~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Arab<br>`capability.language.fonts.arab-und-arab-0.0.1.0` | `Language.Fonts.Arab~~~und-ARAB~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Beng<br>`capability.language.fonts.beng-und-beng-0.0.1.0` | `Language.Fonts.Beng~~~und-BENG~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Cans<br>`capability.language.fonts.cans-und-cans-0.0.1.0` | `Language.Fonts.Cans~~~und-CANS~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Cher<br>`capability.language.fonts.cher-und-cher-0.0.1.0` | `Language.Fonts.Cher~~~und-CHER~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Deva<br>`capability.language.fonts.deva-und-deva-0.0.1.0` | `Language.Fonts.Deva~~~und-DEVA~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Ethi<br>`capability.language.fonts.ethi-und-ethi-0.0.1.0` | `Language.Fonts.Ethi~~~und-ETHI~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Gujr<br>`capability.language.fonts.gujr-und-gujr-0.0.1.0` | `Language.Fonts.Gujr~~~und-GUJR~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Guru<br>`capability.language.fonts.guru-und-guru-0.0.1.0` | `Language.Fonts.Guru~~~und-GURU~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Hans<br>`capability.language.fonts.hans-und-hans-0.0.1.0` | `Language.Fonts.Hans~~~und-HANS~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Hant<br>`capability.language.fonts.hant-und-hant-0.0.1.0` | `Language.Fonts.Hant~~~und-HANT~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Hebr<br>`capability.language.fonts.hebr-und-hebr-0.0.1.0` | `Language.Fonts.Hebr~~~und-HEBR~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Jpan<br>`capability.language.fonts.jpan-und-jpan-0.0.1.0` | `Language.Fonts.Jpan~~~und-JPAN~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Khmr<br>`capability.language.fonts.khmr-und-khmr-0.0.1.0` | `Language.Fonts.Khmr~~~und-KHMR~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Knda<br>`capability.language.fonts.knda-und-knda-0.0.1.0` | `Language.Fonts.Knda~~~und-KNDA~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Kore<br>`capability.language.fonts.kore-und-kore-0.0.1.0` | `Language.Fonts.Kore~~~und-KORE~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Laoo<br>`capability.language.fonts.laoo-und-laoo-0.0.1.0` | `Language.Fonts.Laoo~~~und-LAOO~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Mlym<br>`capability.language.fonts.mlym-und-mlym-0.0.1.0` | `Language.Fonts.Mlym~~~und-MLYM~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Orya<br>`capability.language.fonts.orya-und-orya-0.0.1.0` | `Language.Fonts.Orya~~~und-ORYA~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource PanEuropeanSupplementalFonts<br>`capability.language.fonts.paneuropeansupplementalfonts-0.0.1.0` | `Language.Fonts.PanEuropeanSupplementalFonts~~~~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Sinh<br>`capability.language.fonts.sinh-und-sinh-0.0.1.0` | `Language.Fonts.Sinh~~~und-SINH~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Syrc<br>`capability.language.fonts.syrc-und-syrc-0.0.1.0` | `Language.Fonts.Syrc~~~und-SYRC~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Taml<br>`capability.language.fonts.taml-und-taml-0.0.1.0` | `Language.Fonts.Taml~~~und-TAML~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Telu<br>`capability.language.fonts.telu-und-telu-0.0.1.0` | `Language.Fonts.Telu~~~und-TELU~0.0.1.0` | `"Installed"` | `Components` | Different |
| Restore the captured Windows language font resource Thai<br>`capability.language.fonts.thai-und-thai-0.0.1.0` | `Language.Fonts.Thai~~~und-THAI~0.0.1.0` | `"Installed"` | `Components` | Different |

### Inbox app removal and deprovisioning (49)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Deprovision Microsoft.BingWeather for new profiles<br>`app.provisioning.microsoft.bingweather` | New profiles `Microsoft.BingWeather` | `false` | `Components` | Different |
| Remove Microsoft.BingWeather from the intended user profile<br>`app.user.microsoft.bingweather` | Current user `Microsoft.BingWeather` | `false` | `Components` | Different |
| Deprovision Microsoft.Copilot for new profiles<br>`app.provisioning.microsoft.copilot` | New profiles `Microsoft.Copilot` | `false` | `Components` | Matched |
| Remove Microsoft.Copilot from the intended user profile<br>`app.user.microsoft.copilot` | Current user `Microsoft.Copilot` | `false` | `Components` | Different |
| Deprovision Microsoft.Edge.GameAssist for new profiles<br>`app.provisioning.microsoft.edge.gameassist` | New profiles `Microsoft.Edge.GameAssist` | `false` | `Components` | Matched |
| Remove Microsoft.Edge.GameAssist from the intended user profile<br>`app.user.microsoft.edge.gameassist` | Current user `Microsoft.Edge.GameAssist` | `false` | `Components` | Matched |
| Deprovision Microsoft.GetHelp for new profiles<br>`app.provisioning.microsoft.gethelp` | New profiles `Microsoft.GetHelp` | `false` | `Components` | Different |
| Remove Microsoft.GetHelp from the intended user profile<br>`app.user.microsoft.gethelp` | Current user `Microsoft.GetHelp` | `false` | `Components` | Different |
| Deprovision Microsoft.Getstarted for new profiles<br>`app.provisioning.microsoft.getstarted` | New profiles `Microsoft.Getstarted` | `false` | `Components` | Different |
| Remove Microsoft.Getstarted from the intended user profile<br>`app.user.microsoft.getstarted` | Current user `Microsoft.Getstarted` | `false` | `Components` | Different |
| Deprovision Microsoft.MicrosoftOfficeHub for new profiles<br>`app.provisioning.microsoft.microsoftofficehub` | New profiles `Microsoft.MicrosoftOfficeHub` | `false` | `Components` | Different |
| Remove Microsoft.MicrosoftOfficeHub from the intended user profile<br>`app.user.microsoft.microsoftofficehub` | Current user `Microsoft.MicrosoftOfficeHub` | `false` | `Components` | Different |
| Deprovision Microsoft.MicrosoftSolitaireCollection for new profiles<br>`app.provisioning.microsoft.microsoftsolitairecollection` | New profiles `Microsoft.MicrosoftSolitaireCollection` | `false` | `Components` | Different |
| Remove Microsoft.MicrosoftSolitaireCollection from the intended user profile<br>`app.user.microsoft.microsoftsolitairecollection` | Current user `Microsoft.MicrosoftSolitaireCollection` | `false` | `Components` | Different |
| Deprovision Microsoft.MicrosoftStickyNotes for new profiles<br>`app.provisioning.microsoft.microsoftstickynotes` | New profiles `Microsoft.MicrosoftStickyNotes` | `false` | `Components` | Different |
| Remove Microsoft.MicrosoftStickyNotes from the intended user profile<br>`app.user.microsoft.microsoftstickynotes` | Current user `Microsoft.MicrosoftStickyNotes` | `false` | `Components` | Different |
| Deprovision Microsoft.MixedReality.Portal for new profiles<br>`app.provisioning.microsoft.mixedreality.portal` | New profiles `Microsoft.MixedReality.Portal` | `false` | `Components` | Different |
| Remove Microsoft.MixedReality.Portal from the intended user profile<br>`app.user.microsoft.mixedreality.portal` | Current user `Microsoft.MixedReality.Portal` | `false` | `Components` | Different |
| Deprovision Microsoft.Office.OneNote for new profiles<br>`app.provisioning.microsoft.office.onenote` | New profiles `Microsoft.Office.OneNote` | `false` | `Components` | Different |
| Remove Microsoft.Office.OneNote from the intended user profile<br>`app.user.microsoft.office.onenote` | Current user `Microsoft.Office.OneNote` | `false` | `Components` | Different |
| Deprovision Microsoft.People for new profiles<br>`app.provisioning.microsoft.people` | New profiles `Microsoft.People` | `false` | `Components` | Different |
| Remove Microsoft.People from the intended user profile<br>`app.user.microsoft.people` | Current user `Microsoft.People` | `false` | `Components` | Different |
| Deprovision Microsoft.Wallet for new profiles<br>`app.provisioning.microsoft.wallet` | New profiles `Microsoft.Wallet` | `false` | `Components` | Different |
| Remove Microsoft.Wallet from the intended user profile<br>`app.user.microsoft.wallet` | Current user `Microsoft.Wallet` | `false` | `Components` | Different |
| Deprovision Microsoft.Windows.Ai.Copilot.Provider for new profiles<br>`app.provisioning.microsoft.windows.ai.copilot.provider` | New profiles `Microsoft.Windows.Ai.Copilot.Provider` | `false` | `Components` | Matched |
| Remove Microsoft.Windows.Ai.Copilot.Provider from the intended user profile<br>`app.user.microsoft.windows.ai.copilot.provider` | Current user `Microsoft.Windows.Ai.Copilot.Provider` | `false` | `Components` | Matched |
| Deprovision microsoft.windowscommunicationsapps for new profiles<br>`app.provisioning.microsoft.windowscommunicationsapps` | New profiles `microsoft.windowscommunicationsapps` | `false` | `Components` | Different |
| Remove microsoft.windowscommunicationsapps from the intended user profile<br>`app.user.microsoft.windowscommunicationsapps` | Current user `microsoft.windowscommunicationsapps` | `false` | `Components` | Different |
| Deprovision Microsoft.WindowsFeedbackHub for new profiles<br>`app.provisioning.microsoft.windowsfeedbackhub` | New profiles `Microsoft.WindowsFeedbackHub` | `false` | `Components` | Different |
| Remove Microsoft.WindowsFeedbackHub from the intended user profile<br>`app.user.microsoft.windowsfeedbackhub` | Current user `Microsoft.WindowsFeedbackHub` | `false` | `Components` | Different |
| Deprovision Microsoft.WindowsMaps for new profiles<br>`app.provisioning.microsoft.windowsmaps` | New profiles `Microsoft.WindowsMaps` | `false` | `Components` | Different |
| Remove Microsoft.WindowsMaps from the intended user profile<br>`app.user.microsoft.windowsmaps` | Current user `Microsoft.WindowsMaps` | `false` | `Components` | Different |
| Deprovision Microsoft.Xbox.TCUI for new profiles<br>`app.provisioning.microsoft.xbox.tcui` | New profiles `Microsoft.Xbox.TCUI` | `false` | `Components` | Different |
| Remove Microsoft.Xbox.TCUI from the intended user profile<br>`app.user.microsoft.xbox.tcui` | Current user `Microsoft.Xbox.TCUI` | `false` | `Components` | Different |
| Deprovision Microsoft.XboxApp for new profiles<br>`app.provisioning.microsoft.xboxapp` | New profiles `Microsoft.XboxApp` | `false` | `Components` | Different |
| Remove Microsoft.XboxApp from the intended user profile<br>`app.user.microsoft.xboxapp` | Current user `Microsoft.XboxApp` | `false` | `Components` | Different |
| Deprovision Microsoft.XboxGameOverlay for new profiles<br>`app.provisioning.microsoft.xboxgameoverlay` | New profiles `Microsoft.XboxGameOverlay` | `false` | `Components` | Different |
| Remove Microsoft.XboxGameOverlay from the intended user profile<br>`app.user.microsoft.xboxgameoverlay` | Current user `Microsoft.XboxGameOverlay` | `false` | `Components` | Different |
| Deprovision Microsoft.XboxGamingOverlay for new profiles<br>`app.provisioning.microsoft.xboxgamingoverlay` | New profiles `Microsoft.XboxGamingOverlay` | `false` | `Components` | Different |
| Remove Microsoft.XboxGamingOverlay from the intended user profile<br>`app.user.microsoft.xboxgamingoverlay` | Current user `Microsoft.XboxGamingOverlay` | `false` | `Components` | Different |
| Deprovision Microsoft.XboxIdentityProvider for new profiles<br>`app.provisioning.microsoft.xboxidentityprovider` | New profiles `Microsoft.XboxIdentityProvider` | `false` | `Components` | Different |
| Deprovision Microsoft.XboxSpeechToTextOverlay for new profiles<br>`app.provisioning.microsoft.xboxspeechtotextoverlay` | New profiles `Microsoft.XboxSpeechToTextOverlay` | `false` | `Components` | Different |
| Remove Microsoft.XboxSpeechToTextOverlay from the intended user profile<br>`app.user.microsoft.xboxspeechtotextoverlay` | Current user `Microsoft.XboxSpeechToTextOverlay` | `false` | `Components` | Different |
| Deprovision Microsoft.YourPhone for new profiles<br>`app.provisioning.microsoft.yourphone` | New profiles `Microsoft.YourPhone` | `false` | `Components` | Different |
| Remove Microsoft.YourPhone from the intended user profile<br>`app.user.microsoft.yourphone` | Current user `Microsoft.YourPhone` | `false` | `Components` | Different |
| Deprovision Microsoft.ZuneMusic for new profiles<br>`app.provisioning.microsoft.zunemusic` | New profiles `Microsoft.ZuneMusic` | `false` | `Components` | Different |
| Remove Microsoft.ZuneMusic from the intended user profile<br>`app.user.microsoft.zunemusic` | Current user `Microsoft.ZuneMusic` | `false` | `Components` | Different |
| Deprovision Microsoft.ZuneVideo for new profiles<br>`app.provisioning.microsoft.zunevideo` | New profiles `Microsoft.ZuneVideo` | `false` | `Components` | Different |
| Remove Microsoft.ZuneVideo from the intended user profile<br>`app.user.microsoft.zunevideo` | Current user `Microsoft.ZuneVideo` | `false` | `Components` | Different |

### Windows services (27)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Match disabled startup for AppVClient<br>`service.appvclient` | `AppVClient` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for BcastDVRUserService<br>`service.bcastdvruserservice` | `BcastDVRUserService` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for CDPSvc<br>`service.cdpsvc` | `CDPSvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for CDPUserSvc<br>`service.cdpusersvc` | `CDPUserSvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for DiagTrack<br>`service.diagtrack` | `DiagTrack` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for DialogBlockingService<br>`service.dialogblockingservice` | `DialogBlockingService` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for lfsvc<br>`service.lfsvc` | `lfsvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for MapsBroker<br>`service.mapsbroker` | `MapsBroker` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for MsKeyboardFilter<br>`service.mskeyboardfilter` | `MsKeyboardFilter` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for OneSyncSvc<br>`service.onesyncsvc` | `OneSyncSvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for PimIndexMaintenanceSvc<br>`service.pimindexmaintenancesvc` | `PimIndexMaintenanceSvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for RemoteAccess<br>`service.remoteaccess` | `RemoteAccess` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for RemoteRegistry<br>`service.remoteregistry` | `RemoteRegistry` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for SEMgrSvc<br>`service.semgrsvc` | `SEMgrSvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for ShellHWDetection<br>`service.shellhwdetection` | `ShellHWDetection` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for shpamsvc<br>`service.shpamsvc` | `shpamsvc` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for tzautoupdate<br>`service.tzautoupdate` | `tzautoupdate` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for UevAgentService<br>`service.uevagentservice` | `UevAgentService` | `"disabled"` | `SystemChanges` | Matched |
| Match disabled startup for WbioSrvc<br>`service.wbiosrvc` | `WbioSrvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for wscsvc<br>`service.wscsvc` | `wscsvc` | `"disabled"` | `SystemChanges` + `Security` | Different |
| Match disabled startup for XblAuthManager<br>`service.xblauthmanager` | `XblAuthManager` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for XblGameSave<br>`service.xblgamesave` | `XblGameSave` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for XboxGipSvc<br>`service.xboxgipsvc` | `XboxGipSvc` | `"disabled"` | `SystemChanges` | Different |
| Match disabled startup for XboxNetApiSvc<br>`service.xboxnetapisvc` | `XboxNetApiSvc` | `"disabled"` | `SystemChanges` | Different |
| Match observed startup for WinDefend<br>`service.windefend` | `WinDefend` | `"demand"` | `SystemChanges` + `Security` | Different |
| Match observed startup for WdNisSvc<br>`service.wdnissvc` | `WdNisSvc` | `"disabled"` | `SystemChanges` + `Security` | Different |
| Match observed startup for Sense<br>`service.sense` | `Sense` | `"disabled"` | `SystemChanges` + `Security` | Different |

### Windows security settings (26)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Allow the use of biometrics<br>`gpo.machine.microsoft-biometrics.enabled` | `Local Machine policy\Software\Policies\Microsoft\Biometrics [Enabled]` | `DWord 0` | `Security` | Missing |
| Allow domain users to log on using biometrics<br>`gpo.machine.biometrics-credential-provider.domain-accounts` | `Local Machine policy\Software\Policies\Microsoft\Biometrics\Credential Provider [Domain Accounts]` | `DWord 0` | `Security` | Missing |
| Allow users to log on using biometrics<br>`gpo.machine.biometrics-credential-provider.enabled` | `Local Machine policy\Software\Policies\Microsoft\Biometrics\Credential Provider [Enabled]` | `DWord 0` | `Security` | Missing |
| Configure Windows Defender SmartScreen<br>`gpo.machine.windows-system.enablesmartscreen` | `Local Machine policy\Software\Policies\Microsoft\Windows\System [EnableSmartScreen]` | `DWord 0` | `Security` | Missing |
| Allow antimalware service to startup with normal priority<br>`gpo.machine.microsoft-windows-defender.allowfastservicestartup` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender [AllowFastServiceStartup]` | `DWord 0` | `Security` | Missing |
| Allow antimalware service to remain running always<br>`gpo.machine.microsoft-windows-defender.servicekeepalive` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender [ServiceKeepAlive]` | `DWord 0` | `Security` | Missing |
| Turn off real-time protection<br>`gpo.machine.windows-defender-real-time-protection.disablerealtimemonitoring` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\Real-Time Protection [DisableRealtimeMonitoring]` | `DWord 1` | `Security` | Missing |
| Turn on behavior monitoring<br>`gpo.machine.windows-defender-real-time-protection.disablebehaviormonitoring` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\Real-Time Protection [DisableBehaviorMonitoring]` | `DWord 1` | `Security` | Missing |
| Scan all downloaded files and attachments<br>`gpo.machine.windows-defender-real-time-protection.disableioavprotection` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\Real-Time Protection [DisableIOAVProtection]` | `DWord 1` | `Security` | Missing |
| Monitor file and program activity on your computer<br>`gpo.machine.windows-defender-real-time-protection.disableonaccessprotection` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\Real-Time Protection [DisableOnAccessProtection]` | `DWord 1` | `Security` | Missing |
| Turn on raw volume write notifications<br>`gpo.machine.windows-defender-real-time-protection.disablerawwritenotification` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\Real-Time Protection [DisableRawWriteNotification]` | `DWord 1` | `Security` | Missing |
| Turn on process scanning whenever real-time protection is enabled<br>`gpo.machine.windows-defender-real-time-protection.disablescanonrealtimeenable` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\Real-Time Protection [DisableScanOnRealtimeEnable]` | `DWord 1` | `Security` | Missing |
| Turn off enhanced notifications<br>`gpo.machine.windows-defender-reporting.disableenhancednotifications` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\Reporting [DisableEnhancedNotifications]` | `DWord 1` | `Security` | Missing |
| Suppress all notifications<br>`gpo.machine.windows-defender-ux-configuration.notification_suppress` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\UX Configuration [Notification_Suppress]` | `DWord 1` | `Security` | Missing |
| Suppresses reboot notifications<br>`gpo.machine.windows-defender-ux-configuration.suppressrebootnotification` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender\UX Configuration [SuppressRebootNotification]` | `DWord 1` | `Security` | Missing |
| Hide the Family options area<br>`gpo.machine.windows-defender-security-center-family-options.uilockdown` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender Security Center\Family options [UILockdown]` | `DWord 1` | `Security` | Missing |
| Hide all notifications<br>`gpo.machine.windows-defender-security-center-notifications.disablenotifications` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender Security Center\Notifications [DisableNotifications]` | `DWord 1` | `Security` | Missing |
| Hide non-critical notifications<br>`gpo.machine.windows-defender-security-center-notifications.disableenhancednotifications` | `Local Machine policy\Software\Policies\Microsoft\Windows Defender Security Center\Notifications [DisableEnhancedNotifications]` | `DWord 1` | `Security` | Missing |
| Turn on Security Center (Domain PCs only)<br>`gpo.machine.windows-nt-security-center.securitycenterindomain` | `Local Machine policy\Software\Policies\Microsoft\Windows NT\Security Center [SecurityCenterInDomain]` | `DWord 0` | `Security` | Missing |
| Do not preserve zone information in file attachments<br>`gpo.user.policies-attachments.savezoneinformation` | `Local User policy\Software\Microsoft\Windows\CurrentVersion\Policies\Attachments [SaveZoneInformation]` | `DWord 1` | `Security` | Missing |
| Keep UAC prompts on the interactive desktop<br>`reg.hklm.policies-system.promptonsecuredesktop` | `HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System [PromptOnSecureDesktop]` | `DWord 0` | `Security` | Different |
| Block adding and signing in to Windows with Microsoft accounts<br>`reg.hklm.policies-system.noconnecteduser` | `HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System [NoConnectedUser]` | `DWord 3` | `Security` | Missing |
| Retain the observed LAN Manager authentication compatibility level<br>`reg.hklm.control-lsa.lmcompatibilitylevel` | `HKLM\SYSTEM\CurrentControlSet\Control\Lsa [LmCompatibilityLevel]` | `DWord 1` | `Security` | Missing |
| Match firewall inbound-connection notifications for the Domain profile<br>`security.firewall-notify-on-listen.domain` | Firewall profile `Domain` | `false` | `Security` | Different |
| Match firewall inbound-connection notifications for the Private profile<br>`security.firewall-notify-on-listen.private` | Firewall profile `Private` | `false` | `Security` | Different |
| Match firewall inbound-connection notifications for the Public profile<br>`security.firewall-notify-on-listen.public` | Firewall profile `Public` | `false` | `Security` | Different |

### Edge security settings (5)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Configure Windows Defender SmartScreen<br>`gpo.machine.microsoftedge-phishingfilter.enabledv9` | `Local Machine policy\Software\Policies\Microsoft\MicrosoftEdge\PhishingFilter [EnabledV9]` | `DWord 0` | `Security` | Missing |
| Prevent bypassing Windows Defender SmartScreen prompts for sites<br>`gpo.machine.microsoftedge-phishingfilter.preventoverride` | `Local Machine policy\Software\Policies\Microsoft\MicrosoftEdge\PhishingFilter [PreventOverride]` | `DWord 0` | `Security` | Missing |
| Configure Edge policy PasswordMonitorAllowed<br>`reg.hklm.microsoft-edge.passwordmonitorallowed` | `HKLM\Software\Policies\Microsoft\Edge [PasswordMonitorAllowed]` | `DWord 0` | `Security` | Missing |
| Configure Edge policy SuppressUnsupportedOSWarning<br>`reg.hklm.microsoft-edge.suppressunsupportedoswarning` | `HKLM\Software\Policies\Microsoft\Edge [SuppressUnsupportedOSWarning]` | `DWord 1` | `Security` | Missing |
| Configure Edge policy WindowsHelloForHTTPAuthEnabled<br>`reg.hklm.microsoft-edge.windowshelloforhttpauthenabled` | `HKLM\Software\Policies\Microsoft\Edge [WindowsHelloForHTTPAuthEnabled]` | `DWord 0` | `Security` | Missing |

### Privacy (1)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Allow indexing of encrypted files<br>`gpo.machine.windows-windows-search.allowindexingencryptedstoresoritems` | `Local Machine policy\Software\Policies\Microsoft\Windows\Windows Search [AllowIndexingEncryptedStoresOrItems]` | `DWord 1` | `Security` | Missing |

### Windows Update (1)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Turn off auto-restart notifications for update installations<br>`gpo.machine.windows-windowsupdate.setautorestartnotificationdisable` | `Local Machine policy\Software\Policies\Microsoft\Windows\WindowsUpdate [SetAutoRestartNotificationDisable]` | `DWord 1` | `Security` | Missing |

### Network (1)

| Setting and manifest ID | Windows entry | Requested value | Required opt-in | After reboot |
| --- | --- | --- | --- | --- |
| Share drive mappings between a split token’s linked sessions<br>`reg.hklm.policies-system.enablelinkedconnections` | `HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System [EnableLinkedConnections]` | `DWord 1` | `Security` | Missing |
