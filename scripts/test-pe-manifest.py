import importlib.util
import unittest
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "validator",
    Path(__file__).with_name("check-installer-pe.py")
)

validator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validator)

manifest = b"""
<assembly xmlns="urn:schemas-microsoft-com:asm.v1"
          manifestVersion="1.0">
  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3">
    <security>
      <requestedPrivileges>
        <requestedExecutionLevel
            level="asInvoker" uiAccess="false"/>
      </requestedPrivileges>
    </security>
  </trustInfo>
  <application xmlns="urn:schemas-microsoft-com:asm.v3">
    <windowsSettings>
      <dpiAware xmlns="http://schemas.microsoft.com/SMI/2005/WindowsSettings">true</dpiAware>
      <dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">system</dpiAwareness>
    </windowsSettings>
  </application>
</assembly>
"""


class ManifestTests(unittest.TestCase):

    def test_double_quotes(self):
        validator.validate_manifest(manifest, True)

    def test_single_quotes(self):
        validator.validate_manifest(
            manifest.replace(b'"', b"'"), True
        )

    def test_elevation_rejected(self):
        with self.assertRaises(ValueError):
            validator.validate_manifest(
                manifest.replace(
                    b"asInvoker", b"requireAdministrator"
                )
            )

    def test_uiaccess_rejected(self):
        with self.assertRaises(ValueError):
            validator.validate_manifest(
                manifest.replace(
                    b'uiAccess="false"',
                    b'uiAccess="true"'
                )
            )

    def test_incorrect_dpi_rejected(self):
        with self.assertRaises(ValueError):
            validator.validate_manifest(
                manifest.replace(
                    b">system<", b">unaware<"
                ),
                True
            )

    def test_invalid_pe_rejected(self):
        with self.assertRaises(ValueError):
            validator.extract_manifest(b"Not an executable")

    def test_missing_execution_level(self):
        with self.assertRaises(ValueError):
            validator.validate_manifest(
                manifest.replace(
                    b"requestedExecutionLevel",
                    b"invalidExecutionLevel"
                )
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)