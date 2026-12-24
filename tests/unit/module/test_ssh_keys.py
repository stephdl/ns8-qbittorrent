#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import base64
import os
import stat

import pytest

# Public keys made for these tests, useless elsewhere. The two sk- blobs are built by hand: no device here.
BLOBS = {
    "ssh-ed25519": "AAAAC3NzaC1lZDI1NTE5AAAAIEswn9XUdD3KY73xEAu5KSkXq4VbpX+Tye32EvAu3LOi",
    "ssh-rsa": "AAAAB3NzaC1yc2EAAAADAQABAAABgQCqKWaoBNz7AIaLnPffAcX5GS72pkQx8oimo3gYLold8bLSglp9GxwA1QEXjjFvi8pDp8N4onLKP4FplVGlR6AggawF8I2QlfaD77jcgSvI6OxOYbbttEDm3croQwqANdcylyfAiWrhvsllWbndBUgddahcQdhJThsQmS/tJyzInDGuKJGW9QcdvvGztHX/Q+phpWpl7O8/us6G6IiPOD/js+I0lH8PI5y0zqiIwyZjO8A1ucqe+AEZI2k/P5sukB2NMx7mXeWdx/vnaa+iKMdl/24eYjcVzBsUU1ykaYaWyn6k4OjQM9tkoGLKyN/m4M1yfenmdHya69jt0ZaPQTuWmYtO0glqEIhNDfc9ZT0dCSv/jL9Jvqa/y6OsK+6LABVZNEpvAn1UV+rlyykA+59M+M88Wy8hQgOUc/04dDqC8gLo57fqER3sef6zepujPvPFnqOhTzJsM7ruGtR5TDdT1q+ZHi8WHAFHKSg91ueLu4ax4RXNWeJrb1xrJea/cgU=",
    "ecdsa-sha2-nistp256": "AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBKsmft7aYKcjfBwQStJpsWOeR4cdx/u5w/v/8oPPE9tac8gQ5XW9co6h4d0EtAh29TWnjg2wsz9ZQwl2XuVZ4bs=",
    "ecdsa-sha2-nistp384": "AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBBUiEo7l4zfWX3+NA2k4tOOMi/Vyt6iMNIJxLazk+xLNtGz85kptZCf61G1bfo+JbQdGoReAs6P+2kv+ul5yK8Cm7KfkO+3MuWyhgzQngzMgotM5soEYXTE7/peXJcAwCw==",
    "ecdsa-sha2-nistp521": "AAAAE2VjZHNhLXNoYTItbmlzdHA1MjEAAAAIbmlzdHA1MjEAAACFBAHVy5WJDS1w/147PjV+nElMox07dWKB9/HOr797J7R0jUyu73tSKySZI4/aHtQ3ymPIU3t10SRvl2pLj/YMYTzUwQHprLqOhW66ggXx9A2ESPVrgkDRjCCXplibm8WkmujHEdGoDHuPHgNqwfbVlAFjUCAawOb5GNo/6rw6JoaKbaoHEg==",
    "sk-ssh-ed25519@openssh.com": "AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIG0uDnxcscD2jOiGS6CqChF+nj3fSyAqoijUtu9mYlOZAAAABHNzaDo=",
    "sk-ecdsa-sha2-nistp256@openssh.com": "AAAAInNrLWVjZHNhLXNoYTItbmlzdHAyNTZAb3BlbnNzaC5jb20AAAAIbmlzdHAyNTYAAABBBNw0Sey1dDa8KLa3HFCVucWxTJLiCJzXSgftWIM+U/Vylb/Mb1E4ENZxS25AG/1dUbuC9y0iQbSXtdQbk16Fkk4AAAAEc3NoOg==",
}
ED = BLOBS["ssh-ed25519"]
RSA = BLOBS["ssh-rsa"]


def test_every_accepted_type(qm):
    assert qm.SSH_KEY_TYPES == tuple(BLOBS)
    for key_type, blob in BLOBS.items():
        assert qm.ssh_key_is_valid(f"{key_type} {blob}"), key_type


def test_comment_is_optional_and_may_have_spaces(qm):
    assert qm.ssh_key_is_valid(f"ssh-ed25519 {ED}")
    assert qm.ssh_key_is_valid(f"ssh-ed25519 {ED} laptop of Jane")
    assert qm.ssh_key_is_valid(f"ssh-ed25519   {ED}\tjane@example.org")


@pytest.mark.parametrize("line", [
    'command="/bin/sh" ssh-ed25519 ' + ED,
    'no-pty,from="10.0.0.1" ssh-ed25519 ' + ED,
    'command="echo a b" ssh-rsa ' + RSA,
    "restrict ssh-ed25519 " + ED,
    'environment="X=1" ecdsa-sha2-nistp256 ' + BLOBS["ecdsa-sha2-nistp256"],
])
def test_options_before_the_key_are_refused(qm, line):
    assert not qm.ssh_key_is_valid(line)


def blob_naming(key_type):
    """A blob that names key_type, like the real key of that type would."""
    name = key_type.encode()
    return base64.b64encode(len(name).to_bytes(4, "big") + name + b"\x00\x00\x00\x04abcd").decode()


@pytest.mark.parametrize("key_type", ["ssh-dss", "ssh-ed448", "SSH-ED25519", "ecdsa-sha2-nistp192",
                                      "ssh-ed25519-cert-v01@openssh.com", "ssh-rsa-cert-v01@openssh.com", "rsa", "x"])
def test_unknown_type_is_refused(qm, key_type):
    # The blob names the same type as the label: only the list of known types refuses it
    assert not qm.ssh_key_is_valid(f"{key_type} {blob_naming(key_type)}")


def test_helper_blob_is_accepted_for_a_known_type(qm):
    # Proves the blob of the test above is well formed, so a refusal there comes from the type
    assert qm.ssh_key_is_valid(f"ssh-ed25519 {blob_naming('ssh-ed25519')}")


@pytest.mark.parametrize("blob", [
    "not base64!",
    "AAAA=AAA",
    ED[:-3],
    ED + "%",
])
def test_bad_base64_is_refused(qm, blob):
    assert not qm.ssh_key_is_valid(f"ssh-ed25519 {blob}")


@pytest.mark.parametrize("key_type", list(BLOBS))
@pytest.mark.parametrize("blob_type", list(BLOBS))
def test_blob_of_another_type_is_refused(qm, key_type, blob_type):
    # The label says what ssh will not check: the blob must name the same type
    assert qm.ssh_key_is_valid(f"{key_type} {BLOBS[blob_type]}") == (key_type == blob_type)


@pytest.mark.parametrize("size", [0, 3, 4, 8, 10])
def test_blob_cut_short_is_refused(qm, size):
    # Up to 10 bytes the name "ssh-ed25519" (11 bytes after the length) is not complete
    cut = base64.b64encode(base64.b64decode(ED)[:size]).decode()
    assert not qm.ssh_key_is_valid(f"ssh-ed25519 {cut}")


def test_blob_with_the_right_name_but_a_wrong_length_prefix_is_refused(qm):
    raw = base64.b64decode(ED)
    wrong = base64.b64encode((12).to_bytes(4, "big") + raw[4:]).decode()
    assert not qm.ssh_key_is_valid(f"ssh-ed25519 {wrong}")


@pytest.mark.parametrize("line", ["", "   ", "ssh-ed25519", "ssh-ed25519   ", ED])
def test_incomplete_line_is_refused(qm, line):
    assert not qm.ssh_key_is_valid(line)


def test_key_lines_drop_comments_and_blank_lines(qm):
    text = f"# my keys\n\nssh-ed25519 {ED} one\n   \n  # indented comment\n  ssh-rsa {RSA} two  \r\n"
    assert qm.ssh_key_lines(text) == [f"ssh-ed25519 {ED} one", f"ssh-rsa {RSA} two"]


def test_key_lines_keep_a_hash_inside_a_line(qm):
    assert qm.ssh_key_lines(f"ssh-ed25519 {ED} dev#1") == [f"ssh-ed25519 {ED} dev#1"]


def test_key_lines_of_empty_text(qm):
    assert qm.ssh_key_lines("") == []
    assert qm.ssh_key_lines("\n\n# only a comment\n") == []


def test_read_without_a_file_is_empty(qm):
    assert qm.read_ssh_keys() == ""


def test_write_keeps_only_the_key_lines(qm):
    qm.write_ssh_keys(f"# comment\nssh-ed25519 {ED} one\n\n  ssh-rsa {RSA} two  ")
    with open("ssh_authorized_keys") as fp:
        assert fp.read() == f"ssh-ed25519 {ED} one\nssh-rsa {RSA} two\n"


def test_written_keys_are_readable_by_the_rsync_account(qm):
    qm.write_ssh_keys(f"ssh-ed25519 {ED}")
    assert stat.S_IMODE(os.stat("ssh_authorized_keys").st_mode) == 0o644


def test_write_replaces_the_old_keys_and_leaves_no_temporary_file(qm):
    qm.write_ssh_keys(f"ssh-ed25519 {ED} old")
    qm.write_ssh_keys(f"ssh-rsa {RSA} new")
    assert qm.read_ssh_keys() == f"ssh-rsa {RSA} new\n"
    assert os.listdir(".") == ["ssh_authorized_keys"]


def test_write_of_no_key_empties_the_file(qm):
    qm.write_ssh_keys(f"ssh-ed25519 {ED}")
    qm.write_ssh_keys("# nothing\n")
    assert qm.read_ssh_keys() == ""
    assert os.path.exists("ssh_authorized_keys")
