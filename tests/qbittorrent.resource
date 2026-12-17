*** Settings ***
Library    SSHLibrary
Library    String
Resource    api.resource

*** Variables ***
# Any resolvable-looking name: the schema demands a dot. Requests send it as the Host header.
${TEST_HOST}    qbittorrent.ns8-ci.test
# Not admin: the module must use the chosen name everywhere
${ADMIN_USER}    ci.user
${ADMIN_PASSWORD}    Ci-Test,pass-1
${URL}    https://127.0.0.1
${KEY}    /root/qbt-ci-key
# Two scenarios, chosen by the CI for each run:
# - install: add-module installs the image under test on a clean node, then every suite runs on it.
# - update: add-module installs the stable release of the stephdl forge, 15_update moves it to
#   the image under test with update-module, then the other suites run on the updated module.
${SCENARIO}    install
# A paused magnet with no tracker: it stays in the torrent list and downloads nothing
${CI_TORRENT}    c31781e5b7d09fa70bfc303662851370c8e4513a

*** Keywords ***
Module environment
    [Arguments]    ${name}    ${module}=${module_id}
    ${out} =    Execute Command    runagent -m ${module} printenv ${name}
    RETURN    ${out.strip()}

Services are active
    [Arguments]    ${module}=${module_id}
    ${rc} =    Execute Command
    ...    runagent -m ${module} systemctl --user is-active qbittorrent.service qbittorrent-app.service dufs-app.service rsync-app.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0

WebUI login status
    [Arguments]    ${user}    ${password}
    ${code} =    Execute Command
    ...    curl -sk -o /dev/null -w '\%{http_code}' -X POST -H 'Host: ${TEST_HOST}' -H 'Origin: https://${TEST_HOST}' --data-urlencode 'username=${user}' --data-urlencode 'password=${password}' ${URL}/api/v2/auth/login
    RETURN    ${code}

Log in to the WebUI
    [Documentation]    Return the session cookie as name=value.
    ${out} =    Execute Command
    ...    curl -sk -o /dev/null -D - -X POST -H 'Host: ${TEST_HOST}' -H 'Origin: https://${TEST_HOST}' --data-urlencode 'username=${ADMIN_USER}' --data-urlencode 'password=${ADMIN_PASSWORD}' ${URL}/api/v2/auth/login
    Should Match Regexp    ${out}    ^HTTP/\\S+ 204
    ${cookie} =    Get Regexp Matches    ${out}    (?i)set-cookie: ([^;]+);    1
    Should Not Be Empty    ${cookie}
    RETURN    ${cookie}[0]

HTTP status
    [Arguments]    ${path}    ${options}=
    ${code} =    Execute Command    curl -sk -o /dev/null -w '\%{http_code}' -H 'Host: ${TEST_HOST}' ${options} '${URL}${path}'
    RETURN    ${code}

Files status
    [Documentation]    HTTP status of a /files request, with the account unless told otherwise.
    [Arguments]    ${path}    ${options}=    ${user}=${ADMIN_USER}    ${password}=${ADMIN_PASSWORD}
    ${code} =    HTTP status    /files${path}    -u '${user}:${password}' ${options}
    RETURN    ${code}

Downloads file
    [Arguments]    ${name}    ${content}    ${module}=${module_id}
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Write a download    ${name}    ${content}    ${module}

Write a download
    [Arguments]    ${name}    ${content}    ${module}
    ${rc} =    Execute Command
    ...    runagent -m ${module} podman exec -u 1000 qbittorrent-app sh -c 'mkdir -p "$(dirname /downloads/${name})" && printf %s "${content}" > /downloads/${name}'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0

Module port
    [Arguments]    ${name}    ${module}=${module_id}
    ${config} =    Run task    module/${module}/get-configuration    {}
    RETURN    ${config}[${name}]

Rsync
    [Documentation]    Fetch the downloads into a local directory, return rc and output.
    [Arguments]    ${target}    ${remote}=/    ${key}=${KEY}    ${user}=${ADMIN_USER}
    ${port} =    Module port    ssh_port
    ${out}    ${rc} =    Execute Command
    ...    rsync -a -e "ssh -p ${port} -i ${key} -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR" ${user}@127.0.0.1:${remote} ${target} 2>&1
    ...    return_rc=True
    RETURN    ${rc}    ${out}

Enable the stephdl forge
    # The module is published there, not in the default NS8 repositories.
    # A node that already has it keeps its own entry.
    ${repos} =    Run task    cluster/list-repositories    null
    ${names} =    Evaluate    [r['name'] for r in $repos]
    IF    'stephdl' not in ${names}
        Run task    cluster/add-repository
        ...    {"name":"stephdl","url":"https://forge.de-labrusse.fr/ns8/updates/","status":true}
    END
    # A cache older than the first release would not list qbittorrent
    Run task    cluster/clean-repositories-cache    null

Add the CI torrent
    # The suite before may have just restarted the module: wait for the WebUI
    ${cookie} =    Wait Until Keyword Succeeds    60 seconds    3 seconds    Log in to the WebUI
    # The update scenario added it already: qBittorrent refuses a duplicate
    ${listed} =    Run Keyword And Return Status    The CI torrent is listed
    IF    ${listed}    RETURN
    ${rc} =    Execute Command
    ...    curl -skf -H 'Host: ${TEST_HOST}' -H 'Origin: https://${TEST_HOST}' -H 'Cookie: ${cookie}' --data-urlencode 'urls=magnet:?xt=urn:btih:${CI_TORRENT}&dn=qbittorrent-ci' --data-urlencode 'stopped=true' ${URL}/api/v2/torrents/add
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    Wait Until Keyword Succeeds    30 seconds    2 seconds    The CI torrent is listed

The CI torrent is listed
    ${cookie} =    Wait Until Keyword Succeeds    60 seconds    3 seconds    Log in to the WebUI
    ${out} =    Execute Command    curl -sk -H 'Host: ${TEST_HOST}' -H 'Cookie: ${cookie}' ${URL}/api/v2/torrents/info
    ${hashes} =    Evaluate    [t['hash'] for t in json.loads($out)]    modules=json
    Should Contain    ${hashes}    ${CI_TORRENT}

SSH host key
    [Documentation]    The ed25519 host key that rsync clients pin in known_hosts.
    ${port} =    Module port    ssh_port
    # Skip the "# host SSH-2.0-OpenSSH_x" line: its version changes when the image updates
    ${key} =    Execute Command    ssh-keyscan -t ed25519 -p ${port} 127.0.0.1 2>/dev/null | awk '!/^#/ {print $3}'
    Should Not Be Empty    ${key}
    RETURN    ${key}
