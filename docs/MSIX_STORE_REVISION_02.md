# ProjectShell Microsoft Store packaging revision 02

Application version: 1.2.0
MSIX package version: 1.2.1.0

## Acceptance

- Original runtime examination: 8/8 passed.
- Revised runtime regression: 4/4 passed.
- Installation, removal and reinstallation passed.
- In-place MSIX upgrade passed.
- Existing production profile and shortcut checks passed.
- Native manager manifest declares system DPI awareness.
- Windows GetProcessDpiAwareness returned 1 for the tested manager.

## Outstanding certification findings

WACK overall result: WARNING.

The optional blocked-executable-reference test flags functionality
related to PowerShell and process launching.

The DPI test reports a warning despite independently verified
system DPI awareness.

Microsoft Store certification and publication remain pending.
Windows S Mode compatibility has not been established.

## Distribution boundaries

The traditional installer and application scripts are unchanged.
The existing CI preview remains nonpublishing.
Local test certificates are not public distribution credentials.

## Source reconciliation

The native manager build now references a repository-relative
DPI manifest on Windows and Linux.

Structural PE manifest validation passed local acceptance.
Cross-platform CI and source review are required before merge.

## Local source acceptance

- Manifest regression tests: 7/7 passed.
- Malformed PE tests: 9/9 passed.
- Published traditional installer compatibility verified.
- Existing manager and MSIX source tests passed.
- No existing production release assets replaced.