#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os

DOWNLOADS = "volumes/downloads"


def write(path, text):
    with open(path, "w") as fp:
        fp.write(text)


def read(path):
    with open(path) as fp:
        return fp.read()


def test_without_a_file_the_downloads_are_excluded(qm):
    qm.write_state_exclude(False, "exclude.conf")
    assert read("exclude.conf") == "volumes/downloads\n"


def test_without_a_file_and_with_the_backup_the_list_is_empty(qm):
    qm.write_state_exclude(True, "exclude.conf")
    assert read("exclude.conf") == "\n"


def test_the_downloads_are_added_once(qm):
    qm.write_state_exclude(False, "exclude.conf")
    qm.write_state_exclude(False, "exclude.conf")
    qm.write_state_exclude(False, "exclude.conf")
    assert read("exclude.conf") == "volumes/downloads\n"


def test_the_downloads_are_removed_when_asked(qm):
    qm.write_state_exclude(False, "exclude.conf")
    qm.write_state_exclude(True, "exclude.conf")
    assert DOWNLOADS not in read("exclude.conf")


def test_the_other_lines_stay_in_order(qm):
    write("exclude.conf", "volumes/cache\nstate/tmp\n")
    qm.write_state_exclude(False, "exclude.conf")
    assert read("exclude.conf") == "volumes/cache\nstate/tmp\nvolumes/downloads\n"
    qm.write_state_exclude(True, "exclude.conf")
    assert read("exclude.conf") == "volumes/cache\nstate/tmp\n"


def test_the_other_lines_stay_when_the_downloads_are_in_the_middle(qm):
    write("exclude.conf", "volumes/cache\nvolumes/downloads\nstate/tmp\n")
    qm.write_state_exclude(True, "exclude.conf")
    assert read("exclude.conf") == "volumes/cache\nstate/tmp\n"


def test_a_repeated_downloads_line_is_removed_everywhere(qm):
    write("exclude.conf", "volumes/downloads\nvolumes/cache\nvolumes/downloads\n")
    qm.write_state_exclude(True, "exclude.conf")
    assert read("exclude.conf") == "volumes/cache\n"


def test_a_downloads_line_with_spaces_is_not_duplicated(qm):
    write("exclude.conf", "  volumes/downloads  \nvolumes/cache\n")
    qm.write_state_exclude(False, "exclude.conf")
    assert read("exclude.conf") == "volumes/cache\nvolumes/downloads\n"


def test_a_longer_path_is_not_the_downloads(qm):
    write("exclude.conf", "volumes/downloads/old\nvolumes/downloads2\n")
    qm.write_state_exclude(True, "exclude.conf")
    assert read("exclude.conf") == "volumes/downloads/old\nvolumes/downloads2\n"


def test_no_temporary_file_stays(qm):
    qm.write_state_exclude(False, "exclude.conf")
    qm.write_state_exclude(True, "exclude.conf")
    assert os.listdir(".") == ["exclude.conf"]


def test_the_default_path_is_in_the_install_directory(qm, monkeypatch, tmp_path):
    install = tmp_path / "install"
    (install / "etc").mkdir(parents=True)
    monkeypatch.setenv("AGENT_INSTALL_DIR", str(install))
    qm.write_state_exclude(False)
    assert read(install / "etc" / "state-exclude.conf") == "volumes/downloads\n"
