#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os
import pathlib
import socket
import subprocess
import sys
import urllib.request

import pytest

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path[:0] = [str(ROOT / "tests/unit/stubs"), str(ROOT / "imageroot/pypkg")]

import agent  # noqa: E402,F401
import qbittorrent_module  # noqa: E402

MODULE_VARIABLES = ("ADMIN_USERNAME", "AGENT_INSTALL_DIR", "MODULE_ID", "TCP_PORTS")


@pytest.fixture(autouse=True)
def no_real_calls(monkeypatch):
    """A test cannot start a command or open a connection, whatever it imports."""

    def not_faked(*args, **kwargs):
        pytest.fail(f"real call not faked by this test: {args}")

    monkeypatch.setattr(subprocess, "run", not_faked)
    monkeypatch.setattr(subprocess, "Popen", not_faked)
    monkeypatch.setattr(os, "system", not_faked)
    monkeypatch.setattr(urllib.request, "urlopen", not_faked)
    for name in ("connect", "connect_ex", "sendto"):
        monkeypatch.setattr(socket.socket, name, not_faked)
    monkeypatch.setattr(socket, "getaddrinfo", not_faked)


@pytest.fixture
def qm(tmp_path, monkeypatch):
    """The module library, in an empty state directory and without the variables of a configured module."""
    for key in MODULE_VARIABLES:
        monkeypatch.delenv(key, raising=False)
    # Every path of the module is relative to its state directory
    monkeypatch.chdir(tmp_path)
    # With umask 0 only the mode the module asks for can explain a file mode
    old_umask = os.umask(0)
    yield qbittorrent_module
    os.umask(old_umask)
