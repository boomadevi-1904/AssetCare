"""APK packaging regressions; uses only temporary ZIP fixtures and stdlib."""
from pathlib import Path
import importlib.util
import tempfile
import unittest
import zipfile

spec = importlib.util.spec_from_file_location('package_apk', Path(__file__).parents[1] / 'package_apk.py')
package_apk = importlib.util.module_from_spec(spec)
spec.loader.exec_module(package_apk)


class ApkVerificationTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory(prefix='assetcare-apk-test-')
        self.addCleanup(self.folder.cleanup)
        self.source = Path(self.folder.name) / 'fixture.apk'
        self.metadata = (
            "package: name='com.assetcare.assetcare.demo' versionCode='3' versionName='0.3.0'\n"
            "sdkVersion:'24'\ntargetSdkVersion:'36'\napplication-debuggable\n"
            "native-code: 'arm64-v8a' 'armeabi-v7a' 'x86_64'\n"
        )
        # Tool output fixture only; the real CLI always runs apksigner verify first.
        self.signing = 'Signer #1 certificate DN: C=US, O=Android, CN=Android Debug'
        self.write_archive()

    def write_archive(self, engine='arm64-v8a', empty=False, plugin_abis=None):
        with zipfile.ZipFile(self.source, 'w') as archive:
            if engine:
                archive.writestr(f'lib/{engine}/libflutter.so', b'' if empty else b'engine fixture')
            for abi in (['arm64-v8a', 'armeabi-v7a', 'x86_64'] if plugin_abis is None else plugin_abis):
                archive.writestr(f'lib/{abi}/libplugin.so', b'plugin fixture')

    def verify(self, metadata=None, signing=None, mode='demo'):
        return package_apk.verify_apk(
            self.source, self.metadata if metadata is None else metadata,
            self.signing if signing is None else signing, '0.3.0+3', mode,
        )

    def test_other_abi_plugins_do_not_reject_arm64_flutter_runtime(self):
        result = self.verify()
        self.assertEqual(result['nativeAbis'], ['arm64-v8a', 'armeabi-v7a', 'x86_64'])
        self.assertEqual(result['flutterEngineAbis'], ['arm64-v8a'])
        self.assertEqual(result['applicationId'], 'com.assetcare.assetcare.demo')

    def test_arm64_only_archive_still_accepted(self):
        self.write_archive(plugin_abis=['arm64-v8a'])
        result = self.verify(self.metadata.replace(" 'armeabi-v7a' 'x86_64'", ''))
        self.assertEqual(result['abi'], 'arm64-v8a')

    def test_plugin_only_arm64_directory_does_not_count_as_flutter_runtime(self):
        self.write_archive(engine='x86_64')
        with self.assertRaisesRegex(ValueError, 'ARM64 Flutter engine'):
            self.verify()

    def test_missing_or_empty_flutter_engine_is_rejected(self):
        for engine, empty in [(None, False), ('arm64-v8a', True)]:
            with self.subTest(engine=engine, empty=empty):
                self.write_archive(engine=engine, empty=empty)
                with self.assertRaisesRegex(ValueError, 'ARM64 Flutter engine'):
                    self.verify()

    def test_missing_advertised_arm64_abi_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'advertise arm64-v8a'):
            self.verify(self.metadata.replace("'arm64-v8a' ", ''))

    def test_wrong_application_mode_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'application ID'):
            self.verify(mode='fullstack')

    def test_fullstack_identity_remains_supported(self):
        result = self.verify(self.metadata.replace('com.assetcare.assetcare.demo', 'com.assetcare.assetcare'), mode='fullstack')
        self.assertEqual(result['applicationId'], 'com.assetcare.assetcare')

    def test_version_mismatch_is_rejected(self):
        for before, after in [("versionCode='3'", "versionCode='2'"), ("versionName='0.3.0'", "versionName='0.2.0'")]:
            with self.subTest(field=before), self.assertRaisesRegex(ValueError, 'version'):
                self.verify(self.metadata.replace(before, after))

    def test_release_or_other_certificate_is_rejected(self):
        with self.assertRaisesRegex(ValueError, 'debuggable'):
            self.verify(self.metadata.replace('application-debuggable\n', ''))
        with self.assertRaisesRegex(ValueError, 'Android Debug'):
            self.verify(signing='Signer #1 certificate DN: CN=Other certificate')

    def test_unsupported_or_missing_sdk_metadata_is_rejected(self):
        for metadata in [self.metadata.replace("sdkVersion:'24'", "sdkVersion:'23'"), self.metadata.replace("targetSdkVersion:'36'", '')]:
            with self.subTest(metadata=metadata), self.assertRaisesRegex(ValueError, 'SDK'):
                self.verify(metadata)


if __name__ == '__main__':
    unittest.main()
