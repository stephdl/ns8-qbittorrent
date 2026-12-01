*** Settings ***
Library    SSHLibrary
Resource    qbittorrent.resource

*** Variables ***
${TARGET}    /root/qbt-ci-rsync/

*** Test Cases ***
The downloads are fetched with rsync
    Downloads file    rsync/movie.mkv    payload
    Execute Command    rm -rf ${TARGET}
    ${rc}    ${out} =    Rsync    ${TARGET}
    Should Be Equal As Integers    ${rc}    0    ${out}
    ${content} =    Execute Command    cat ${TARGET}rsync/movie.mkv
    Should Be Equal    ${content}    payload

The SSH key gets no shell
    ${port} =    Module port    ssh_port
    ${out} =    Execute Command
    ...    ssh -p ${port} -i ${KEY} -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ${ADMIN_USER}@127.0.0.1 id 2>&1
    Should Not Contain    ${out}    uid=
    Should Contain    ${out}    rrsync error

The rsync server is read-only
    Execute Command    echo x > /root/qbt-ci-upload.txt
    ${port} =    Module port    ssh_port
    ${out}    ${rc} =    Execute Command
    ...    rsync -a -e "ssh -p ${port} -i ${KEY} -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null" /root/qbt-ci-upload.txt ${ADMIN_USER}@127.0.0.1:/ 2>&1
    ...    return_rc=True
    Should Not Be Equal As Integers    ${rc}    0
    Should Contain    ${out}    read-only

The rsync cannot leave the downloads
    ${rc}    ${out} =    Rsync    /root/qbt-ci-escape/    remote=/../etc/
    Should Not Be Equal As Integers    ${rc}    0
    Should Contain    ${out}    do not use ..

An unknown key is refused
    Execute Command    rm -f /root/qbt-ci-other && ssh-keygen -q -t ed25519 -N '' -f /root/qbt-ci-other
    ${rc}    ${out} =    Rsync    /root/qbt-ci-other-dir/    key=/root/qbt-ci-other
    Should Not Be Equal As Integers    ${rc}    0
    Should Contain    ${out}    Permission denied

Removing the key closes the access
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","ssh_authorized_keys":""}
    ${rc}    ${out} =    Rsync    /root/qbt-ci-after/
    Should Not Be Equal As Integers    ${rc}    0
    [Teardown]    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","ssh_authorized_keys":"${ssh_public_key}"}
