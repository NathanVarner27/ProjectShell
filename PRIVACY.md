# ProjectShell Privacy Policy

**Effective date: December 31, 2026**
**Maintainer: NathanVarner27**

This policy applies to ProjectShell, the standalone Windows project and PowerShell session manager, including its Microsoft Store distribution.

## Information collected and transmitted

ProjectShell is designed to operate locally. It does not require an account and does not incorporate developer-operated analytics, advertising trackers, or automatic telemetry. ProjectShell does not transfer information to other networked systems unless specifically requested by the user or person installing or operating it. The developer does not receive, sell, or share the local profile information through the application's ordinary operation.

## Information stored on your device

To provide its functionality, ProjectShell stores user-selected project names, folder paths, startup commands, shortcut settings, workspace and tool locations, desktop preferences, and optional dependency requests. It may create local diagnostic information, migration receipts and backups. These records can contain personal information if you enter it or if it appears in a local path or command. They are used to manage your projects, launch sessions, configure shortcuts, diagnose problems, and support recovery.

Application settings and related records are normally stored under `%LOCALAPPDATA%\ProjectShell` or a user-configured local data root. A portable instance uses its adjacent private data directory. Shortcuts and imported workspaces are stored in locations you select. ProjectShell may pass the selected project starting directory to a launched child process through a process-scoped environment variable. It does not provide the entire profile store to that child process.

## External services and user-directed actions

Commands, scripts, applications and installers you choose to launch may access the network or process information under their own privacy policies. The optional Nathan's Catalogue integration creates a local dependency request and may open the separately installed Catalogue application for review. ProjectShell does not automatically approve dependency installation. Microsoft Store, Windows, GitHub and other distribution or support services may independently process information under their own policies. This policy does not govern those services or third-party tools.

## Optional local AI, memory, and activity tracking

The ordinary project manager does not require an AI model. When you choose local AI setup or coding review, ProjectShell may inspect local hardware (CPU, RAM, GPU and storage), installed tool locations and versions, local model names and digests, and the selected local handler. Model and dependency acquisition is a separate, user-approved network action; external providers may receive the requested tool or model identifiers and your IP address under their own policies.

For a reviewed coding request, you choose the source excerpts, attachments, handoff text, linked component references and manually saved memory notes to include. The selected context and question are passed to the reviewed local AI route (such as an existing loopback Ollama handler or the configured OpenCode interface). ProjectShell's controlled local routes do not automatically send your entire project to a cloud service or enable autonomous editing. Other separately installed tools and handler configurations remain subject to their own settings and privacy policies. Avoid including credentials, sensitive personal information or files you are not authorized to share.

Local AI review directories may retain selected context, private workspace copies, model identities, hashes, timings, outcomes, logs, proposal evidence and rollback files. Separately installed tools may maintain their own session records. The user explicitly controls proposal review, local test commands and promotion. Approved test commands can access resources outside the staged folder or contact a network; a private review copy is not an operating-system sandbox.

Project memory consists of manually saved notes. The global pool is the default sharing mode when memory is enabled, with private, scoped, group and disabled modes. You review the available notes and select what to include in a request; turning memory off blocks future access but does not recall text already submitted or automatically delete retained notes. Review the memory settings before saving confidential project information.

Optional NDLog activity tracking is off by default. If you link an existing local NDLog installation and enable tracking, Basic records fixed outcome events; Verbose additionally records bounded numeric counts. The bridge does not transmit prompts, model answers, source text or memory notes. NDLog maintains its own records and controls; turning off tracking stops new reporting but does not erase earlier events.

## Support communications

If you voluntarily contact the maintainer or submit a GitHub issue, the information you provide may be used to respond, investigate defects and improve ProjectShell. Public GitHub issues are visible to others. Do not post passwords, tokens, personal paths, private project files, or unredacted diagnostic records. GitHub handles submitted information according to its own privacy practices.

## Retention, deletion and user control

Local records remain on your device until you remove or change them. Updates and normal uninstallation may preserve profiles and workspaces. You can edit project information in ProjectShell and, if you no longer need it, remove the saved data folder after reviewing and backing up its contents. Remove only ProjectShell-created shortcuts and records you intend to delete; do not delete unrelated projects or tools. See the [uninstallation instructions](https://github.com/NathanVarner27/ProjectShell/blob/main/README.md#uninstall-projectshell-manual-user-controlled). For information voluntarily supplied to the maintainer, you may request correction or deletion through the contact channel below, subject to applicable law and the limitations of third-party platforms.

## Security and children

ProjectShell relies on Windows user permissions and requests administrator privileges through Windows UAC when applicable. Local configuration, memory, context and review files are not intended as secure credential storage and are not separately encrypted by ProjectShell. Use Windows permissions and appropriate local storage protection. Do not save signing credentials, tokens or passwords in memory notes or ordinary context files. No system can guarantee absolute security. ProjectShell is a general-purpose development utility, is not directed specifically at children, and does not knowingly collect children's personal information through ordinary application operation.

## Changes and contact

Changes to this policy will be published at this URL with an updated effective date. Questions or privacy requests may be directed to the maintainer through the [ProjectShell issue tracker](https://github.com/NathanVarner27/ProjectShell/issues). For privacy-sensitive matters, first request a suitable private contact channel without including sensitive information in a public issue.

Related documentation: [ProjectShell README](https://github.com/NathanVarner27/ProjectShell/blob/main/README.md) and [code signing policy](https://github.com/NathanVarner27/ProjectShell/blob/main/CODE_SIGNING_POLICY.md).
