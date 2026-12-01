*** Settings ***
Library    SSHLibrary
Resource    qbittorrent.resource

*** Keywords ***
The restore has run
    # Without it the checks below would pass against the old module.
    Should Be True    ${restored}    the restore did not complete

*** Test Cases ***
Record the module before the backup
    ${uuid} =    Module environment    MODULE_UUID
    Set Suite Variable    ${module_uuid}    ${uuid}
    Set Suite Variable    ${old_module_id}    ${module_id}
    Set Suite Variable    ${restored}    ${FALSE}
    # The downloads stay out of the backup unless asked
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${ADMIN_USER}","backup_downloads":true}
    Downloads file    backup/kept.txt    kept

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

Back up qbittorrent
    # run-backup skips a disabled backup, so enable it on a far schedule.
    ${bid} =    Run task    cluster/add-backup
    ...    {"name":"qbittorrent-test","instances":["${module_id}"],"repository":"${repository}","schedule":"*-12-31 03:17:00","retention":1,"enabled":true}
    Set Suite Variable    ${backup_id}    ${bid}
    Run task    cluster/run-backup    {"id":${backup_id}}
    ${snapshots} =    Run task    cluster/read-backup-snapshots
    ...    {"repository":"${repository}","path":"qbittorrent/${module_uuid}"}
    Should Not Be Empty    ${snapshots}
    Set Suite Variable    ${snapshot}    ${snapshots}[-1][id]

Restore qbittorrent in place
    ${out} =    Run task    cluster/restore-module
    ...    {"repository":"${repository}","path":"qbittorrent/${module_uuid}","snapshot":"${snapshot}","node":1,"replace":true}
    Should Be Equal    ${out}[module_uuid]    ${module_uuid}
    Should Not Be Equal    ${out}[module_id]    ${old_module_id}
    Set Global Variable    ${module_id}    ${out}[module_id]
    Set Suite Variable    ${restored}    ${TRUE}
    ${rc} =    Execute Command    runagent -m ${old_module_id} true
    ...    return_rc=True    return_stdout=False
    Should Not Be Equal As Integers    ${rc}    0    ${old_module_id} must be gone after a replace

qbittorrent runs again after the restore
    [Setup]    The restore has run
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Services are active

The settings are restored
    [Setup]    The restore has run
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[host]    ${TEST_HOST}
    Should Be True    ${config}[route_configured]
    Should Be True    ${config}[backup_downloads]
    Should Be Equal    ${config}[ssh_authorized_keys]    ${ssh_public_key}\n

The restored module uses its own ports
    [Setup]    The restore has run
    # Ports are not in the backup: the core allocates them to the new module
    ${ports} =    Module environment    TCP_PORTS
    ${ports} =    Evaluate    [int(p) for p in "${ports}".split(",")]
    ${ssh} =    Module port    ssh_port
    ${torrent} =    Module port    torrent_port
    Should Be Equal As Integers    ${ssh}    ${ports}[3]
    Should Be Equal As Integers    ${torrent}    ${ports}[2]
    ${out} =    Execute Command    firewall-cmd --info-service=${module_id}
    Should Contain    ${out}    ${ssh}/tcp

The account is restored
    [Setup]    The restore has run
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[admin_username]    ${ADMIN_USER}
    ${cookie} =    Log in to the WebUI
    ${code} =    Files status    /
    Should Be Equal    ${code}    200

The downloads are restored
    [Setup]    The restore has run
    ${content} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app cat /downloads/backup/kept.txt
    Should Be Equal    ${content}    kept
    ${uid} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app stat -c %u /downloads
    Should Be Equal    ${uid.strip()}    1000

rsync works with the restored key
    [Setup]    The restore has run
    Execute Command    rm -rf /root/qbt-ci-restored/
    ${rc}    ${out} =    Rsync    /root/qbt-ci-restored/
    Should Be Equal As Integers    ${rc}    0    ${out}
    ${content} =    Execute Command    cat /root/qbt-ci-restored/backup/kept.txt
    Should Be Equal    ${content}    kept

Remove the test backup
    Run task    cluster/remove-backup    {"id":${backup_id}}
    IF    ${repository_created}
        Run task    cluster/remove-backup-repository    {"id":"${repository}"}
    END
