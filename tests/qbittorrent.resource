*** Settings ***
Library    SSHLibrary
Library    String
Resource    api.resource

*** Variables ***
# Any resolvable-looking name: the schema demands a dot. Requests send it as the Host header.
${TEST_HOST}    qbittorrent.ns8-ci.test
${ADMIN_PASSWORD}    Ci-Test,pass-1
${URL}    https://127.0.0.1
${KEY}    /root/qbt-ci-key

*** Keywords ***
Module environment
    [Arguments]    ${name}    ${module}=${module_id}
    ${out} =    Execute Command    runagent -m ${module} printenv ${name}
    RETURN    ${out.strip()}

Services are active
    [Arguments]    ${module}=${module_id}
    ${rc} =    Execute Command
    ...    runagent -m ${module} systemctl --user is-active qbittorrent.service qbittorrent-app.service dufs-app.service files-proxy-app.service rsync-app.service
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0

Log in to the WebUI
    [Documentation]    Return the session cookie as name=value.
    ${out} =    Execute Command
    ...    curl -sk -o /dev/null -D - -X POST -H 'Host: ${TEST_HOST}' -H 'Origin: https://${TEST_HOST}' --data-urlencode username=admin --data-urlencode 'password=${ADMIN_PASSWORD}' ${URL}/api/v2/auth/login
    Should Match Regexp    ${out}    ^HTTP/\\S+ 204
    ${cookie} =    Get Regexp Matches    ${out}    (?i)set-cookie: ([^;]+);    1
    Should Not Be Empty    ${cookie}
    RETURN    ${cookie}[0]

HTTP status
    [Arguments]    ${path}    ${options}=
    ${code} =    Execute Command    curl -sk -o /dev/null -w '\%{http_code}' -H 'Host: ${TEST_HOST}' ${options} '${URL}${path}'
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
    [Arguments]    ${target}    ${remote}=/    ${key}=${KEY}
    ${port} =    Module port    ssh_port
    ${out}    ${rc} =    Execute Command
    ...    rsync -a -e "ssh -p ${port} -i ${key} -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR" admin@127.0.0.1:${remote} ${target} 2>&1
    ...    return_rc=True
    RETURN    ${rc}    ${out}
