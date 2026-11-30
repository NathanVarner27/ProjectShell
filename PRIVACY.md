# ProjectShell Privacy Policy

**Effective date: November 29, 2026**  
**Maintainer: NathanVarner27**

This policy applies to ProjectShell, the standalone Windows project and PowerShell session manager, including its Microsoft Store distribution.

## Information collected and transmitted

ProjectShell is designed to operate locally. It does not require an account and does not incorporate developer-operated analytics, advertising trackers, or automatic telemetry. ProjectShell does not transfer information to other networked systems unless specifically requested by the user or person installing or operating it. The developer does not receive, sell, or share the local profile information through the application's ordinary operation.

## Information stored on your device

To provide its functionality, ProjectShell stores user-selected project names, folder paths, startup commands, shortcut settings, workspace and tool locations, desktop preferences, and optional dependency requests. It may create local diagnostic information, migration receipts and backups. These records can contain personal information if you enter it or if it appears in a local path or command. They are used to manage your projects, launch sessions, configure shortcuts, diagnose problems, and support recovery.

Application settings and related records are normally stored under `%LOCALAPPDATA%\ProjectShell`. Shortcuts and imported workspaces are stored in locations you select. ProjectShell may pass the selected project starting directory to a launched child process through a process-scoped environment variable. It does not provide the entire profile store to that child process.

## External services and user-directed actions

Commands, scripts, applications and installers you choose to launch may access the network or process information under their own privacy policies. The optional Nathan's Catalogue integration creates a local dependency request and may open the separately installed Catalogue application for review. ProjectShell does not automatically approve dependency installation. Microsoft Store, Windows, GitHub and other distribution or support services may independently process information under their own policies. This policy does not govern those services or third-party tools.

## Support communications

If you voluntarily contact the maintainer or submit a GitHub issue, the information you provide may be used to respond, investigate defects and improve ProjectShell. Public GitHub issues are visible to others. Do not post passwords, tokens, personal paths, private project files, or unredacted diagnostic records. GitHub handles submitted information according to its own privacy practices.

## Retention, deletion and user control

Local records remain on your device until you remove or change them. Updates and normal uninstallation may preserve profiles and workspaces. You can edit project information in ProjectShell and, if you no longer need it, remove the saved data folder after reviewing and backing up its contents. Remove only ProjectShell-created shortcuts and records you intend to delete; do not delete unrelated projects or tools. See the [uninstallation instructions](https://github.com/NathanVarner27/ProjectShell/blob/main/README.md#uninstall-projectshell-manual-user-controlled). For information voluntarily supplied to the maintainer, you may request correction or deletion through the contact channel below, subject to applicable law and the limitations of third-party platforms.

## Security and children

ProjectShell relies on Windows user permissions and requests administrator privileges through Windows UAC when applicable. Local configuration files are not intended as secure credential storage. No system can guarantee absolute security. ProjectShell is a general-purpose development utility, is not directed specifically at children, and does not knowingly collect children's personal information through ordinary application operation.

## Changes and contact

Changes to this policy will be published at this URL with an updated effective date. Questions or privacy requests may be directed to the maintainer through the [ProjectShell issue tracker](https://github.com/NathanVarner27/ProjectShell/issues). For privacy-sensitive matters, first request a suitable private contact channel without including sensitive information in a public issue.

Related documentation: [ProjectShell README](https://github.com/NathanVarner27/ProjectShell/blob/main/README.md) and [code signing policy](https://github.com/NathanVarner27/ProjectShell/blob/main/CODE_SIGNING_POLICY.md).
