#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import pytest


@pytest.mark.parametrize("name", ["abc", "admin", "jane.doe", "a_b-c", "A1b", "0day", "a" * 32, "x.y", "a--"])
def test_valid_names(qm, name):
    assert qm.username_is_valid(name)


@pytest.mark.parametrize("name", [
    "", "a", "ab", "a" * 33, "-abc", ".abc", "_abc", "ab c", "ab/c", "ab:c", "ab@c", "jané", "ab\n", "abc\n", "abc\nabc",
    "a;rm", "$(id)",
])
def test_invalid_names(qm, name):
    assert not qm.username_is_valid(name)


def test_length_limits(qm):
    assert not qm.username_is_valid("a" * 2)
    assert qm.username_is_valid("a" * 3)
    assert qm.username_is_valid("a" * 32)
    assert not qm.username_is_valid("a" * 33)


@pytest.mark.parametrize("name", ["root", "daemon", "nobody", "sshd", "www-data", "wheel", "ftp", "mail", "kvm"])
def test_reserved_names(qm, name):
    assert not qm.username_is_valid(name)


def test_reserved_names_are_case_sensitive_like_the_system(qm):
    assert qm.username_is_valid("Root")


@pytest.mark.parametrize("password", ["Abcdefgh123!", "Secret-Pass-12", "aA1!aA1!aA1!aA1!", "Pässword-123x"])
def test_strong_passwords(qm, password):
    assert qm.password_is_strong(password)


@pytest.mark.parametrize("password", [
    "", "Abcdefg123!", "abcdefgh123!", "ABCDEFGH123!", "Abcdefghijk!", "Abcdefghijk1", "a" * 40,
])
def test_weak_passwords(qm, password):
    # In order: empty, 11 characters, no capital, no lower case, no digit, no symbol, one class only
    assert not qm.password_is_strong(password)


def test_a_symbol_may_be_a_space(qm):
    assert qm.password_is_strong("Abcdefgh 123")


def test_ports_are_split_in_the_order_of_the_core(qm, monkeypatch):
    monkeypatch.setenv("TCP_PORTS", "20001,20002,20003,20004")
    assert qm.ports() == {"webui": 20001, "files": 20002, "torrent": 20003, "ssh": 20004}


def test_ports_ignore_the_extra_ones(qm, monkeypatch):
    monkeypatch.setenv("TCP_PORTS", "1,2,3,4,5")
    assert qm.ports() == {"webui": 1, "files": 2, "torrent": 3, "ssh": 4}


def test_ports_need_four_values(qm, monkeypatch):
    monkeypatch.setenv("TCP_PORTS", "1,2,3")
    with pytest.raises(ValueError):
        qm.ports()


def test_ports_need_the_variable(qm):
    with pytest.raises(KeyError):
        qm.ports()


def test_ports_env_file(qm, monkeypatch):
    monkeypatch.setenv("TCP_PORTS", "20001,20002,20003,20004")
    qm.write_ports_env("ports.env")
    with open("ports.env") as fp:
        assert fp.read() == "WEBUI_PORT=20001\nFILES_PORT=20002\nTORRENT_PORT=20003\nSSH_PORT=20004\n"
