"""Release naming and package identity consistency; no publishing or installation."""
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
VERSION = "1.3.0"


class ReleaseVersionTests(unittest.TestCase):
    def text(self, relative):
        return (ROOT / relative).read_text(encoding="utf-8-sig")

    def test_traditional_install_and_ci_names(self):
        source = self.text("Install-ProjectShell.ps1")
        self.assertIn(f"('DisplayVersion','{VERSION}')", source)
        test = self.text("tests/Test-Native-Unattended.ps1")
        self.assertIn(f"DisplayVersion -ne '{VERSION}'", test)
        w = self.text(".github/workflows/installer-build.yml")
        for name in (f"ProjectShell-v{VERSION}-Windows-x64.zip",
                     f"ProjectShell-v{VERSION}-Windows-x64-Setup.exe",
                     f"ProjectShell-v{VERSION}-release-unsigned"):
            self.assertIn(name, w)
        self.assertNotIn("ProjectShell-v1.2.0-", w)

    def test_preview_and_store_identity_separate(self):
        ns = {"p": "http://schemas.microsoft.com/appx/manifest/foundation/windows10"}
        store = ET.fromstring(self.text("packaging/msix-store/AppxManifest.xml"))
        identity = store.find("p:Identity", ns)
        self.assertEqual(identity.get("Name"), "NathanVarner27.ProjectShell")
        self.assertEqual(identity.get("Publisher"), "CN=1FFDF845-F97E-45FB-9F58-B0BE9D443336")
        self.assertEqual(identity.get("Version"), VERSION+".0")
        preview = self.text("scripts/msix_preview_ci.py")
        self.assertIn("NAME = 'ProjectShell.CI.Preview'", preview)
        self.assertIn(f"VERSION = '{VERSION}.0'", preview)
        self.assertIn(f'Version="{VERSION}.0"', preview)
        self.assertIn(f"ProjectShell-v{VERSION}-CI-UNSIGNED-STRUCTURAL-ONLY.msix",
                      self.text(".github/workflows/manager-msix-preview.yml"))

    def test_pilot_current_names_and_legacy_readback(self):
        w = self.text(".github/workflows/ghcr-distribution-pilot.yml")
        self.assertIn(f"review-{VERSION}-rc1", w)
        self.assertIn(f"ProjectShell-v{VERSION}-release-unsigned", w)
        self.assertNotIn("ProjectShell-v1.2.0-", w)
        r = self.text(".github/workflows/ghcr-existing-readback.yml")
        self.assertIn("default: '1.2.0'", r)
        self.assertIn("- '1.3.0'", r)
        self.assertNotIn("packages: write", r)

    def test_changelog_preserves_previous_version(self):
        c = self.text("CHANGELOG.md")
        self.assertLess(c.index("ProjectShell v1.3.0"), c.index("ProjectShell v1.2.0"))
        self.assertTrue((ROOT/"docs/PROJECTSHELL_RELEASE_V1_3_0.md").is_file())
