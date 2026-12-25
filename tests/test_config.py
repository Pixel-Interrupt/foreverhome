"""Build and project configuration: the things that must never drift, because changing
them on the phone means a reinstall, and a reinstall means losing the homestead."""
import os
import re
import shutil
import subprocess

from conftest import GAME, ROOT

PRESETS = (GAME / "export_presets.cfg").read_text()
PROJECT = (GAME / "project.godot").read_text()


def setting(text, key):
    m = re.search(rf'^{re.escape(key)}=(.*)$', text, re.M)
    return m.group(1).strip('"') if m else None


def test_package_id_is_permanent():
    assert setting(PRESETS, "package/unique_name") == "app.foreverhome.game"


def test_uninstall_offers_to_keep_the_homestead():
    assert setting(PRESETS, "package/retain_data_on_uninstall") == "true"


def test_versions_agree():
    assert setting(PRESETS, "version/name") == setting(PROJECT, "config/version")


def test_data_files_are_packed():
    assert "data/*" in setting(PRESETS, "include_filter")


def test_adaptive_icon_has_all_three_layers():
    for layer in ("foreground", "background", "monochrome"):
        path = setting(PRESETS, f"launcher_icons/adaptive_{layer}_432x432")
        assert path and (GAME / path.replace("res://", "")).exists(), f"missing {layer} layer"


def test_env_example_names_the_signing_settings():
    text = (ROOT / ".env.example").read_text()
    for var in ("FOREVERHOME_KEYSTORE", "FOREVERHOME_KEYSTORE_USER", "FOREVERHOME_KEYSTORE_PASSWORD"):
        assert re.search(rf"^{var}=", text, re.M), f".env.example is missing {var}"


def test_build_refuses_without_the_signing_key(tmp_path):
    (tmp_path / "scripts").mkdir()
    shutil.copy(ROOT / "scripts" / "build_apk.sh", tmp_path / "scripts")
    env = {k: v for k, v in os.environ.items() if not k.startswith("FOREVERHOME_")}
    p = subprocess.run(["bash", str(tmp_path / "scripts" / "build_apk.sh")], capture_output=True, text=True, env=env)
    assert p.returncode != 0
    assert "FOREVERHOME_KEYSTORE" in p.stderr


def test_the_phone_keeps_a_log_file():
    """0.72.1: logcat came back empty in three of five pulls, so Godot writes its own log on the
    phone (file logging is on for every platform, not only the PC's default) and the deploy
    pulls files/logs/*.log alongside logcat; an absent log stays absent."""
    assert setting(PROJECT, "file_logging/enable_file_logging") == "true"
    assert setting(PROJECT, "file_logging/log_path") == "user://logs/godot.log"
    assert int(setting(PROJECT, "file_logging/max_log_files")) >= 2
    deploy = (ROOT / "scripts" / "deploy.sh").read_text()
    assert "files/logs" in deploy and "logcat -d" in deploy
