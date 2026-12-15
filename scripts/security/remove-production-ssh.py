#!/usr/bin/env python3
"""Audit/remove SSH settings for the named production host, never print private keys.
Default: audit current user. --all-users --apply requires root. Shared identities
are retained and reported for revocation on the server, not destroyed locally.
"""
import argparse
import base64
import hashlib
import hmac
import json
import os
from pathlib import Path
import pwd
import re
import shlex
import signal
import shutil
import stat
import subprocess
import tempfile

HOST = '77.37.41.201'
DEDICATED_FINGERPRINT = 'SHA256:E/I2YmzEJlL97SdQ11uNUMkwkNPN65xwzESaaTMFpv0'
PROTOCOL_NAMES = {'database-tunnel-key', 'database-tunnel-key.pub', 'config.json', 'known_hosts', 'database-control.sock'}


def fingerprint(path):
    result = subprocess.run(['/usr/bin/ssh-keygen', '-lf', str(path)], capture_output=True, text=True)
    fields = result.stdout.split()
    return fields[1] if result.returncode == 0 and len(fields) > 1 else None


def atomic_text(path, value):
    original = path.stat()
    fd, tmp = tempfile.mkstemp(prefix='.production-access-cleanup-', dir=str(path.parent))
    try:
        os.fchmod(fd, stat.S_IMODE(original.st_mode) & 0o700)
        if os.geteuid() == 0:
            os.fchown(fd, original.st_uid, original.st_gid)
        with os.fdopen(fd, 'w') as f:
            f.write(value)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def config_blocks(text):
    blocks, current = [], []
    for line in text.splitlines(keepends=True):
        if re.match(r'^\s*(Host|Match)\s+', line, re.I) and current:
            blocks.append(current)
            current = []
        current.append(line)
    if current:
        blocks.append(current)
    return blocks


def is_production(block):
    for line in block:
        try:
            parts = shlex.split(line, comments=True)
        except ValueError:
            continue
        if not parts:
            continue
        directive = parts[0].lower()
        if directive in ('host', 'hostname', 'proxyjump'):
            targets = [target for part in parts[1:] for target in part.split(',')]
            if any(target == HOST or re.fullmatch(r'(?:[^@\s]+@)?' + re.escape(HOST) + r'(?::[0-9]+)?', target) or re.fullmatch(r'\[' + re.escape(HOST) + r'\]:[0-9]+', target) for target in targets):
                return True
    return False


def known_host_matches(value):
    if value == HOST or re.fullmatch(r'\[' + re.escape(HOST) + r'\]:\d+', value):
        return True
    if value.startswith('|1|'):
        try:
            _, _, salt, signature = value.split('|')
            return any(hmac.compare_digest(hmac.new(base64.b64decode(salt), name.encode(), hashlib.sha1).digest(), base64.b64decode(signature)) for name in (HOST, '[' + HOST + ']:22'))
        except (ValueError, TypeError):
            return False
    return False


def audit_home(home, apply):
    report = {'home': str(home), 'actions': [], 'shared_keys_requiring_server_review': []}
    app = home / 'Library/Application Support/Workflow Ventas/ssh'
    try:
        if app.exists():
            if app.is_symlink():
                report['actions'].append({'path': str(app), 'status': 'symlink_removed_target_requires_review' if apply else 'symlink_target_requires_review'})
                if apply:
                    app.unlink()
            else:
                config = app / 'config.json'
                profile = json.loads(config.read_text()) if config.exists() else {}
                public = app / 'database-tunnel-key.pub'
                matches = profile.get('host') == HOST or (public.exists() and fingerprint(public) == DEDICATED_FINGERPRINT)
                if matches:
                    report['actions'].append({'path': str(app), 'status': 'removed_production_key_directory' if apply else 'would_remove_production_key_directory'})
                    if apply:
                        shutil.rmtree(app)
                else:
                    report['actions'].append({'path': str(app), 'status': 'not_identified_as_production'})
    except PermissionError:
        report['actions'].append({'path': str(app), 'status': 'requires_administrator'})
    except (OSError, ValueError) as error:
        report['actions'].append({'path': str(app), 'status': type(error).__name__})
    ssh = home / '.ssh'
    try:
        if ssh.is_symlink():
            report['actions'].append({'path': str(ssh), 'status': 'shared_ssh_symlink_requires_review'})
        if ssh.exists() and not ssh.is_symlink():
            list(ssh.iterdir())  # rglob alone can silently skip an unreadable directory.
            for path in ssh.rglob('*'):
                if path.is_symlink() or not path.is_file():
                    continue
                if path.name == 'config' or path.suffix == '.conf' or path.name.startswith('config.'):
                    text = path.read_text()
                    blocks = config_blocks(text)
                    production = [b for b in blocks if is_production(b)]
                    if production:
                        for block in production:
                            for line in block:
                                try:
                                    parts = shlex.split(line, comments=True)
                                except ValueError:
                                    continue
                                if len(parts) > 1 and parts[0].lower() == 'identityfile':
                                    report['shared_keys_requiring_server_review'].append(parts[1])
                        report['actions'].append({'path': str(path), 'status': 'production_blocks_removed' if apply else 'would_remove_production_blocks', 'blocks': len(production)})
                        if apply:
                            atomic_text(path, ''.join(''.join(b) for b in blocks if not is_production(b)))
                elif path.name.startswith('known_hosts'):
                    result, changed = [], False
                    for line in path.read_text().splitlines(keepends=True):
                        fields = line.split()
                        offset = 1 if fields and fields[0].startswith('@') else 0
                        if len(fields) <= offset:
                            result.append(line)
                            continue
                        original = fields[offset].split(',')
                        remaining = [host for host in original if not known_host_matches(host)]
                        if original == remaining:
                            result.append(line)
                        else:
                            changed = True
                            if remaining:
                                result.append(line.replace(fields[offset], ','.join(remaining), 1))
                    if changed:
                        report['actions'].append({'path': str(path), 'status': 'production_host_removed' if apply else 'would_remove_production_host'})
                        if apply:
                            atomic_text(path, ''.join(result))
                elif path.suffix == '.pub' and fingerprint(path) == DEDICATED_FINGERPRINT:
                    private = path.with_suffix('')
                    for entry in (path, private):
                        if entry.is_file() and not entry.is_symlink():
                            report['actions'].append({'path': str(entry), 'status': 'removed_dedicated_key' if apply else 'would_remove_dedicated_key'})
                            if apply:
                                entry.unlink()
    except PermissionError:
        report['actions'].append({'path': str(ssh), 'status': 'requires_administrator'})
    except (OSError, UnicodeError) as error:
        report['actions'].append({'path': str(ssh), 'status': type(error).__name__})
    return report


def stop_sessions(apply):
    result = []
    rows = subprocess.check_output(['/bin/ps', '-axo', 'pid=,uid=,comm='], text=True)
    for line in rows.splitlines():
        values = line.split(None, 2)
        if len(values) != 3 or values[2].rsplit('/', 1)[-1] != 'ssh':
            continue
        pid, uid = int(values[0]), int(values[1])
        args = subprocess.run(['/bin/ps', '-p', str(pid), '-o', 'args='], capture_output=True, text=True).stdout
        if HOST not in args:
            continue
        status = 'would_stop'
        if apply:
            try:
                os.kill(pid, signal.SIGTERM)
                status = 'termination_requested'
            except PermissionError:
                status = 'requires_administrator'
            except ProcessLookupError:
                status = 'already_stopped'
        result.append({'pid': pid, 'uid': uid, 'status': status})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true')
    parser.add_argument('--all-users', action='store_true')
    options = parser.parse_args()
    if options.apply and options.all_users and os.geteuid() != 0:
        parser.error('--all-users --apply requires an administrator via sudo')
    homes = {Path.home()}
    if options.all_users:
        homes.update(p for p in Path('/Users').iterdir() if p.is_dir() and p.name != 'Shared')
        homes.add(Path('/var/root'))
        homes.update(Path(user.pw_dir) for user in pwd.getpwall() if user.pw_uid >= 500 and user.pw_dir.startswith('/Users/'))
    print(json.dumps({'host': HOST, 'apply': options.apply, 'sessions': stop_sessions(options.apply), 'homes': [audit_home(home, options.apply) for home in sorted(homes)], 'remote_key_revocation_required': True, 'dedicated_public_fingerprint': DEDICATED_FINGERPRINT}, indent=2))


if __name__ == '__main__':
    main()
