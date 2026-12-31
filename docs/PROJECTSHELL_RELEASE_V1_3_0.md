# ProjectShell v1.3.0 release candidate

The source introduces supervised local AI development. It is not proof of autonomous coding.

## Source and local acceptance

- [ ] Verify this exact version-change branch, all Windows PowerShell 5.1/7 regression scripts, local AI fixture runner and Python package tests.
- [ ] Signed local commit; inspect public diff before feature push.
- [ ] All applicable feature and pull-request CI checks pass. Merge only with approval.

## Artifacts and deployment

- [ ] Successful main CI for the exact candidate merge: native x64 launcher, installer ZIP and self-contained Setup EXE, SHA-256 and GitHub build attestations; separate structural-only MSIX preview.
- [ ] Independently verify ZIP contents and hashes; test actual Setup EXE startup/unattended install, upgrade retaining user data, launch, shortcuts, and uninstall on Windows without overwriting development data. Verify the AI launch preflight on the upgraded build.
- [ ] Review license, privacy, release notes, binary signing status and public asset names. Authenticode unsigned is not a verified Windows publisher. Build attestations do not substitute for Authenticode.
- [ ] Approve release tag and GitHub release separately, then check public asset readback and checksums.
- [ ] Package manager updates are separate: Scoop, Chocolatey and WinGet with correct manifests and upgrade tests.
- [ ] GHCR is only an explicitly approved test-only OCI distribution pilot; readback supports original 1.2.0 and new 1.3.0 artifact names.
- [ ] Store candidate manifest is 1.3.0.0 with the existing Store identity/publisher. Structural CI preview has its own identity and is not install-tested, signed or Store-ready. Build, sign/submit and verify the actual Store package separately.
- [ ] Portable source setup remains independent; do not include any personal profiles, credentials, models, memory or logs in public files.

No tag, release, package write, Store submission or installation is performed by this checklist.
