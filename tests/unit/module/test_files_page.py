#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os
import stat

import pytest

HASH = "$6$saltsalt$abcdefghijklmnopqrstuvwxyz0123456789ABCDEF"


def set_secret(content):
    os.makedirs("secrets", exist_ok=True)
    with open("secrets/webui.env", "w") as fp:
        fp.write(content)


def test_read_secret_without_a_file_is_empty(qm):
    assert qm.read_secret("FILES_PASSWORD_SHA512") == ""


def test_read_secret_picks_the_named_line(qm):
    set_secret(f"WEBUI_PASSWORD_PBKDF2=salt:digest\nFILES_PASSWORD_SHA512={HASH}\n")
    assert qm.read_secret("FILES_PASSWORD_SHA512") == HASH
    assert qm.read_secret("WEBUI_PASSWORD_PBKDF2") == "salt:digest"


def test_read_secret_keeps_equal_signs_of_the_value(qm):
    set_secret("WEBUI_PASSWORD_PBKDF2=c2FsdA==:ZGlnZXN0PT0=\n")
    assert qm.read_secret("WEBUI_PASSWORD_PBKDF2") == "c2FsdA==:ZGlnZXN0PT0="


def test_read_secret_of_an_unknown_name_is_empty(qm):
    set_secret(f"FILES_PASSWORD_SHA512={HASH}\n")
    assert qm.read_secret("OTHER") == ""
    # Only a whole name matches, not the start of one
    assert qm.read_secret("FILES_PASSWORD") == ""


def test_read_secret_ignores_a_line_without_equal_sign(qm):
    set_secret("FILES_PASSWORD_SHA512\n")
    assert qm.read_secret("FILES_PASSWORD_SHA512") == ""


def test_webui_password_set_follows_the_file(qm):
    assert not qm.webui_password_set()
    set_secret("")
    assert qm.webui_password_set()


def test_dufs_env_without_a_secret_file_stops_and_writes_nothing(qm):
    with pytest.raises(SystemExit, match="No password hash"):
        qm.write_dufs_env("dufs.env")
    assert os.listdir(".") == []


def test_dufs_env_without_a_hash_stops_and_writes_nothing(qm):
    # The other hash is set: only the one of the file page counts
    set_secret("WEBUI_PASSWORD_PBKDF2=salt:digest\nFILES_PASSWORD_SHA512=\n")
    with pytest.raises(SystemExit, match="No password hash"):
        qm.write_dufs_env("dufs.env")
    assert os.listdir(".") == ["secrets"]


def test_dufs_env_keeps_the_old_file_when_it_stops(qm):
    set_secret("FILES_PASSWORD_SHA512=\n")
    with open("dufs.env", "w") as fp:
        fp.write("DUFS_AUTH=old\n")
    with pytest.raises(SystemExit):
        qm.write_dufs_env("dufs.env")
    with open("dufs.env") as fp:
        assert fp.read() == "DUFS_AUTH=old\n"


def test_dufs_env_with_a_hash_is_private(qm):
    set_secret(f"FILES_PASSWORD_SHA512={HASH}\n")
    qm.write_dufs_env("dufs.env")
    assert stat.S_IMODE(os.stat("dufs.env").st_mode) == 0o600
    assert sorted(os.listdir(".")) == ["dufs.env", "secrets"]


def test_dufs_env_content_with_the_default_user(qm):
    set_secret(f"FILES_PASSWORD_SHA512={HASH}\n")
    qm.write_dufs_env("dufs.env")
    with open("dufs.env") as fp:
        assert fp.read() == f"DUFS_AUTH=admin:{HASH}@/:rw\n"


def test_dufs_env_content_with_the_user_of_the_module(qm, monkeypatch):
    monkeypatch.setenv("ADMIN_USERNAME", "jane.doe")
    set_secret(f"FILES_PASSWORD_SHA512={HASH}\n")
    qm.write_dufs_env("dufs.env")
    with open("dufs.env") as fp:
        assert fp.read() == f"DUFS_AUTH=jane.doe:{HASH}@/:rw\n"


def test_dufs_env_replaces_an_old_file_and_keeps_it_private(qm):
    set_secret(f"FILES_PASSWORD_SHA512={HASH}\n")
    with open("dufs.env", "w") as fp:
        fp.write("DUFS_AUTH=old\n")
    os.chmod("dufs.env", 0o644)
    qm.write_dufs_env("dufs.env")
    with open("dufs.env") as fp:
        assert fp.read() == f"DUFS_AUTH=admin:{HASH}@/:rw\n"
    assert stat.S_IMODE(os.stat("dufs.env").st_mode) == 0o600
