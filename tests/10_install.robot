*** Settings ***
Library    SSHLibrary
Resource    qbittorrent.resource

*** Test Cases ***
Install qbittorrent
    # install: the image under test. update: the stable release of the stephdl forge,
    # that 15_update moves to the image under test.
    IF    '${SCENARIO}' == 'update'
        Enable the stephdl forge
        ${image} =    Set Variable    qbittorrent
    ELSE
        ${image} =    Set Variable    ${IMAGE_URL}
    END
    ${output}  ${rc} =    Execute Command    add-module ${image} 1
    ...    return_rc=True
    Should Be Equal As Integers    ${rc}  0
    &{output} =    Evaluate    ${output}
    Set Global Variable    ${module_id}    ${output.module_id}

Four TCP ports are allocated
    ${ports} =    Module environment    TCP_PORTS
    ${count} =    Evaluate    len("${ports}".split(","))
    Should Be Equal As Integers    ${count}    4

An invalid SSH key is rejected
    # The validation of the image under test: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from the stable release
    ${out} =    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","admin_password":"${ADMIN_PASSWORD}","ssh_authorized_keys":"ssh-ed25519 not-a-key"}
    ...    rc_expected=2    decode_json=${FALSE}
    Should Contain    ${out}    ssh_key_invalid

A weak password is rejected
    # The validation of the image under test: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from the stable release
    ${out} =    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","admin_password":"short"}
    ...    rc_expected=2    decode_json=${FALSE}
    Should Contain    ${out}    admin_password_too_weak

A password of 11 characters is rejected
    # The validation of the image under test: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from the stable release
    ${out} =    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","admin_password":"Abcdefgh-1!"}
    ...    rc_expected=2    decode_json=${FALSE}
    Should Contain    ${out}    admin_password_too_weak

The user name is required
    # The validation of the image under test: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from the stable release
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_password":"${ADMIN_PASSWORD}"}
    ...    rc_expected=10    decode_json=${FALSE}

A user name of the rsync image is rejected
    # The validation of the image under test: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from the stable release
    ${out} =    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"root","admin_password":"${ADMIN_PASSWORD}"}
    ...    rc_expected=2    decode_json=${FALSE}
    Should Contain    ${out}    admin_username_invalid

An invalid user name is rejected
    # The validation of the image under test: the install scenario covers it
    Skip If    '${SCENARIO}' == 'update'    the update scenario starts from the stable release
    # A ";" would break the line in qBittorrent.conf
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"ci;user","admin_password":"${ADMIN_PASSWORD}"}
    ...    rc_expected=10    decode_json=${FALSE}

Configure qbittorrent
    Execute Command    rm -f ${KEY} ${KEY}.pub && ssh-keygen -q -t ed25519 -N '' -f ${KEY}
    ${pub} =    Execute Command    cat ${KEY}.pub
    Set Global Variable    ${ssh_public_key}    ${pub.strip()}
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","admin_password":"${ADMIN_PASSWORD}","ssh_authorized_keys":"${ssh_public_key}"}
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Services are active

The configuration reads back
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Be Equal    ${config}[admin_username]    ${ADMIN_USER}
    Should Be True    ${config}[admin_password_set]
    Should Be True    ${config}[route_configured]
    Should Be Equal    ${config}[ssh_authorized_keys]    ${ssh_public_key}\n
    # The ports come from TCP_PORTS of the core, never from the module environment
    ${ports} =    Module environment    TCP_PORTS
    ${ports} =    Evaluate    [int(p) for p in "${ports}".split(",")]
    Should Be Equal As Integers    ${config}[ssh_port]    ${ports}[3]
    Should Be Equal As Integers    ${config}[torrent_port]    ${ports}[2]
    ${env} =    Execute Command    runagent -m ${module_id} env | grep -E '^(WEBUI|FILES|SSH|TORRENT)_PORT=' || true
    Should Be Empty    ${env}

The torrent and SSH ports are open in the firewall
    ${port} =    Module port    ssh_port
    ${torrent} =    Module port    torrent_port
    ${out} =    Execute Command    firewall-cmd --info-service=${module_id}
    Should Contain    ${out}    ${port}/tcp
    Should Contain    ${out}    ${torrent}/tcp
    Should Contain    ${out}    ${torrent}/udp

The downloads volume belongs to qBittorrent
    ${uid} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app stat -c %u /downloads
    Should Be Equal    ${uid.strip()}    1000
