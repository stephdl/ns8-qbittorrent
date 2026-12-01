*** Settings ***
Library    SSHLibrary
Library    Collections
Resource    qbittorrent.resource

*** Keywords ***
The restore has run
    # Without it the checks below would pass against the old module.
    Should Be True    ${restored}    the restore did not complete

Configure the backup of the downloads
    [Arguments]    ${enabled}
    # No password and no keys in the request: the current ones stay
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","backup_downloads":${enabled}}
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Services are active

Back up and restore in place
    Set Suite Variable    ${restored}    ${FALSE}
    # A restore gives the module a new id, so each cycle backs up the current one.
    # run-backup skips a disabled backup, so enable it on a far schedule.
    ${bid} =    Run task    cluster/add-backup
    ...    {"name":"qbittorrent-test","instances":["${module_id}"],"repository":"${repository}","schedule":"*-12-31 03:17:00","retention":5,"enabled":true}
    Append To List    ${backup_ids}    ${bid}
    ${before} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"qbittorrent/${module_uuid}"}    rc_expected=${None}
    Run task    cluster/run-backup    {"id":${bid}}
    ${snapshots} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"qbittorrent/${module_uuid}"}
    ${latest} =    Evaluate    max($snapshots, key=lambda s: s['timestamp'])
    ${known} =    Evaluate    [s['id'] for s in $before] if isinstance($before, list) else []
    Should Not Contain    ${known}    ${latest}[id]    the backup made no new snapshot
    ${old_module_id} =    Set Variable    ${module_id}
    ${out} =    Run task    cluster/restore-module
    ...    {"repository":"${repository}","path":"qbittorrent/${module_uuid}","snapshot":"${latest}[id]","node":1,"replace":true}
    Should Be Equal    ${out}[module_uuid]    ${module_uuid}
    Should Not Be Equal    ${out}[module_id]    ${old_module_id}
    Set Global Variable    ${module_id}    ${out}[module_id]
    ${rc} =    Execute Command    runagent -m ${old_module_id} true
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    ${old_module_id} must be gone after a replace
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active
    Set Suite Variable    ${restored}    ${TRUE}

The account opens the WebUI
    ${cookie} =    Log in to the WebUI

The account opens the files
    ${code} =    Files status    /
    Should Be Equal    ${code}    200

The restored module works
    [Documentation]    Checks that hold after any restore, with or without the downloads.
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Be Equal    ${config}[admin_username]    ${ADMIN_USER}
    Should Be True    ${config}[route_configured]
    Should Be Equal    ${config}[ssh_authorized_keys]    ${ssh_public_key}\n
    # The restore runs configure-module again, which recreates both routes
    Wait Until Keyword Succeeds    60 seconds    3 seconds    The account opens the WebUI
    # dufs may answer a few seconds after the WebUI
    Wait Until Keyword Succeeds    60 seconds    3 seconds    The account opens the files
    # Ports are not in the backup: the core allocates them to the new module
    ${ports} =    Module environment    TCP_PORTS
    ${ports} =    Evaluate    [int(p) for p in "${ports}".split(",")]
    Should Be Equal As Integers    ${config}[torrent_port]    ${ports}[2]
    Should Be Equal As Integers    ${config}[ssh_port]    ${ports}[3]
    ${out} =    Execute Command    firewall-cmd --info-service=${module_id}
    Should Contain    ${out}    ${config}[ssh_port]/tcp
    Should Contain    ${out}    ${config}[torrent_port]/udp
    # The torrent list lives in qbittorrent-config, always in the backup
    The CI torrent is listed
    # The host keys are in the backup: rsync clients keep trusting the server
    ${key} =    SSH host key
    Should Be Equal    ${key}    ${host_key}
    ${uid} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app stat -c %u /downloads
    Should Be Equal    ${uid.strip()}    1000

*** Test Cases ***
Record the module before the backup
    ${uuid} =    Module environment    MODULE_UUID
    Set Suite Variable    ${module_uuid}    ${uuid}
    Set Suite Variable    ${restored}    ${FALSE}
    @{ids} =    Create List
    Set Suite Variable    @{backup_ids}    @{ids}
    Add the CI torrent
    ${key} =    SSH host key
    Set Suite Variable    ${host_key}    ${key}

Use the node local backup repository
    # A repository URL must be unique: reuse the node's one if it exists.
    ${ip} =    Execute Command    redis-cli hget node/1/vpn ip_address
    ${url} =    Set Variable    webdav:http://${ip.strip()}:4694
    ${repos} =    Run task    cluster/list-backup-repositories    {}
    ${found} =    Evaluate    [r['id'] for r in $repos['repositories'] if r['url'] == $url]
    IF    ${found}
        Set Suite Variable    ${repository}    ${found}[0]
        Set Suite Variable    ${repository_created}    ${FALSE}
    ELSE
        ${out} =    Run task    cluster/add-backup-repository
        ...    {"provider":"cluster","name":"qbittorrent-test","url":"${url}","password":"","parameters":{}}
        Set Suite Variable    ${repository}    ${out}[id]
        Set Suite Variable    ${repository_created}    ${TRUE}
    END

Back up and restore with the downloads
    Configure the backup of the downloads    true
    Downloads file    backup/kept.txt    kept
    # Unfinished pieces are never backed up, even with the downloads
    Downloads file    temp/partial.bin    partial
    Back up and restore in place

The module works after a restore with the downloads
    [Setup]    The restore has run
    The restored module works
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be True    ${config}[backup_downloads]

The downloads come back without the unfinished pieces
    [Setup]    The restore has run
    ${content} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app cat /downloads/backup/kept.txt
    Should Be Equal    ${content}    kept
    ${rc} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app test -e /downloads/temp/partial.bin
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    temp must stay out of the backup

rsync works with the restored key
    [Setup]    The restore has run
    Execute Command    rm -rf /root/qbt-ci-restored/
    ${rc}    ${out} =    Rsync    /root/qbt-ci-restored/
    Should Be Equal As Integers    ${rc}    0    ${out}
    ${content} =    Execute Command    cat /root/qbt-ci-restored/backup/kept.txt
    Should Be Equal    ${content}    kept

Back up and restore without the downloads
    # The default: only the settings and the torrent list are in the backup
    Configure the backup of the downloads    false
    Downloads file    backup/not-kept.txt    not kept
    Back up and restore in place

The module works after a restore without the downloads
    [Setup]    The restore has run
    The restored module works
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Not Be True    ${config}[backup_downloads]

The downloads stay out of the backup
    [Setup]    The restore has run
    ${rc} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app test -e /downloads/backup/not-kept.txt
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    the downloads must stay out of the backup

Remove the test backups
    FOR    ${bid}    IN    @{backup_ids}
        Run task    cluster/remove-backup    {"id":${bid}}
    END
    IF    ${repository_created}
        Run task    cluster/remove-backup-repository    {"id":"${repository}"}
    END
