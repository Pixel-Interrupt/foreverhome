"""Security checks: no secrets, keystores or deployment details in committed files."""
import os
import re
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEXT = ('.py', '.gd', '.sh', '.cfg', '.godot', '.tscn', '.md', '.yml', '.toml', '.svg', '.example')


def tracked_files():
    try:
        out = subprocess.run(['git', 'ls-files'], cwd=ROOT, capture_output=True, text=True, check=True).stdout
        files = out.split()
    except (subprocess.CalledProcessError, FileNotFoundError):
        files = []
    if not files:  # not a git checkout: walk the tree
        for root, dirs, names in os.walk(ROOT):
            dirs[:] = [d for d in dirs if d not in ('.git', '.godot', 'build', '__pycache__', '.pytest_cache', 'venv')]
            files += [os.path.relpath(os.path.join(root, n), ROOT) for n in names]
    return [f for f in files if f.endswith(TEXT) or os.path.basename(f) in ('.gitignore', '.env.example')]


def read(f):
    with open(os.path.join(ROOT, f), encoding='utf-8', errors='replace') as fh:
        return fh.read()


def test_no_hardcoded_secrets():
    patterns = [
        r'api[_-]?key\s*=\s*["\'][^"\']{8,}["\']',
        r'password\s*=\s*["\'](?!\$)[^"\']+["\']',  # a "$VAR" reference is not a secret
        r'discord(app)?\.com/api/webhooks/\d+',
        r'gh[pousr]_[A-Za-z0-9]{30,}',
        r'-----BEGIN [A-Z ]*PRIVATE KEY-----',
    ]
    for f in tracked_files():
        if f == 'tests/test_security.py':
            continue
        text = read(f)
        for p in patterns:
            assert not re.search(p, text, re.I), f'possible secret in {f}: {p}'


def test_export_preset_carries_no_keystore_credentials():
    text = read('game/export_presets.cfg')
    for key in ('keystore/debug_password', 'keystore/release_password', 'keystore/release_user'):
        m = re.search(rf'^{re.escape(key)}="(.*)"$', text, re.M)
        assert m is None or m.group(1) == '', f'{key} must stay empty; pass it via the environment'


def test_no_private_addresses_in_committed_files():
    # The phone's address belongs in .env (PHONE_ADB), never in the repo.
    rfc1918 = re.compile(r'\b(10\.\d{1,3}|192\.168|172\.(1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}\b')
    for f in tracked_files():
        assert not rfc1918.search(read(f)), f'private address in {f}'


def test_gitignore_covers_secrets_and_build_output():
    ignore = read('.gitignore').split()
    for pattern in ('.env', '*.keystore', '*.jks', '*.apk', 'build/', '.godot/'):
        assert pattern in ignore, f'.gitignore is missing {pattern}'


def test_no_signing_key_in_the_repo():
    # The key lives outside the repo (see README.md, Building, Signing); only its path is in .env.
    for root, dirs, names in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in ('.git', '.godot', 'venv', 'build')]
        for n in names:
            assert not n.endswith(('.keystore', '.jks', '.p12')), f'signing key inside the repo: {os.path.join(root, n)}'


def test_env_example_holds_no_password():
    text = read('.env.example')
    m = re.search(r'^FOREVERHOME_KEYSTORE_PASSWORD=(.*)$', text, re.M)
    assert m and m.group(1).strip() == '', 'the keystore password belongs in .env only'


def test_world_files_validate_input():
    # Imported files come from outside the app: they must be checked for the format before use.
    store = read('game/sim/save/store.gd')
    assert 'd.get("format") != Codec.FORMAT' in store
    assert 'Migrate.is_newer' in store
