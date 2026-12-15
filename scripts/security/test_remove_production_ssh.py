import base64
import hashlib
import hmac
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('cleanup', Path(__file__).with_name('remove-production-ssh.py'))
cleanup = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cleanup)


class CleanupTests(unittest.TestCase):
    def test_audit_has_no_effect_and_apply_preserves_unrelated_config_and_shared_key(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory); ssh = home / '.ssh'; ssh.mkdir()
            config = ssh / 'config'
            config.write_text('Host github.com\n HostName github.com\n IdentityFile ~/.ssh/id_ed25519\n\nHost prefix-test\n HostName 77.37.41.201.example\n\nHost production\n HostName 77.37.41.201\n IdentityFile ~/.ssh/id_ed25519\n')
            key = ssh / 'id_ed25519'; key.write_text('synthetic shared identity')
            original = config.read_text()
            cleanup.audit_home(home, False)
            self.assertEqual(config.read_text(), original)
            report = cleanup.audit_home(home, True)
            self.assertIn('github.com', config.read_text())
            self.assertNotIn('HostName 77.37.41.201\n', config.read_text())
            self.assertIn('77.37.41.201.example', config.read_text())
            self.assertTrue(key.exists())
            self.assertEqual(report['shared_keys_requiring_server_review'], ['~/.ssh/id_ed25519'])

    def test_plain_and_hashed_production_known_hosts_are_removed_without_touching_other_hosts(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory); ssh = home / '.ssh'; ssh.mkdir()
            salt = b'synthetic salt'
            hashed = '|1|' + base64.b64encode(salt).decode() + '|' + base64.b64encode(hmac.new(salt,cleanup.HOST.encode(),hashlib.sha1).digest()).decode()
            known = ssh / 'known_hosts'
            known.write_text('github.com ssh-ed25519 synthetic\n' + cleanup.HOST + ' ssh-ed25519 synthetic\n' + hashed + ' ssh-ed25519 synthetic\n')
            cleanup.audit_home(home, True)
            self.assertEqual(known.read_text(), 'github.com ssh-ed25519 synthetic\n')
            self.assertFalse((ssh / 'known_hosts.old').exists())

    def test_verified_dedicated_directory_including_key_backups_is_removed(self):
        with tempfile.TemporaryDirectory() as directory:
            home=Path(directory); app=home / 'Library/Application Support/Workflow Ventas/ssh'; app.mkdir(parents=True)
            (app/'config.json').write_text(json.dumps({'host':cleanup.HOST}))
            (app/'database-tunnel-key').write_text('synthetic key')
            (app/'database-tunnel-key.backup').write_text('synthetic backup')
            cleanup.audit_home(home, True)
            self.assertFalse(app.exists())

    def test_another_server_and_symlink_target_are_not_deleted(self):
        with tempfile.TemporaryDirectory() as directory:
            home=Path(directory); app=home / 'Library/Application Support/Workflow Ventas/ssh'; app.mkdir(parents=True)
            (app/'config.json').write_text(json.dumps({'host':'unrelated.example'}))
            cleanup.audit_home(home,True)
            self.assertTrue(app.exists())
            outside=home/'other-access'; outside.mkdir(); (outside/'key').write_text('synthetic unrelated key')
            (app/'config.json').unlink(); app.rmdir(); app.symlink_to(outside)
            cleanup.audit_home(home,True)
            self.assertFalse(app.is_symlink()); self.assertTrue((outside/'key').exists())


if __name__ == '__main__':
    unittest.main()
