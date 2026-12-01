*** Settings ***
Library    SSHLibrary
Resource    qbittorrent.resource

*** Variables ***
# Its dot matched "root:" when the rsync image checked the name with a regex
${NEW_USER}    ro.t

*** Keywords ***
Configure the user name
    [Arguments]    ${user}
    # No password in the request: the current one stays
    Run task    module/${module_id}/configure-module
    ...    {"host":"${TEST_HOST}","lets_encrypt":false,"admin_username":"${user}","ssh_authorized_keys":"${ssh_public_key}"}
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Services are active

Files answer
    [Arguments]    ${expected}    ${path}    ${user}
    ${code} =    Files status    ${path}    user=${user}
    Should Be Equal    ${code}    ${expected}

Rsync answers
    [Arguments]    ${expected}    ${user}
    ${rc}    ${out} =    Rsync    /root/qbt-ci-rename/    user=${user}
    Should Be Equal As Integers    ${rc}    ${expected}    ${out}

WebUI answers
    [Arguments]    ${expected}    ${user}
    ${code} =    WebUI login status    ${user}    ${ADMIN_PASSWORD}
    Should Be Equal    ${code}    ${expected}

*** Test Cases ***
The WebUI accepts the chosen account
    ${cookie} =    Log in to the WebUI

The WebUI rejects a wrong password
    ${code} =    WebUI login status    ${ADMIN_USER}    wrong
    Should Be Equal    ${code}    401

The files ask for the account
    ${out} =    Execute Command
    ...    curl -sk -o /dev/null -D - -H 'Host: ${TEST_HOST}' ${URL}/files/
    Should Match Regexp    ${out}    ^HTTP/\\S+ 401
    Should Match Regexp    ${out}    (?i)www-authenticate: Basic

The files open without a qBittorrent session
    ${code} =    Files status    /
    Should Be Equal    ${code}    200

The files reject a wrong password
    ${code} =    Files status    /    password=Wrong-pass-123
    Should Be Equal    ${code}    401

A file can be downloaded and deleted
    Downloads file    web/a.txt    hello
    ${code} =    Files status    /web/a.txt
    Should Be Equal    ${code}    200
    ${code} =    Files status    /web?zip
    Should Be Equal    ${code}    200
    ${code} =    Files status    /web/a.txt    -X DELETE
    Should Be Equal    ${code}    204

The files cannot be uploaded or renamed
    Downloads file    web/b.txt    hello
    ${code} =    Files status    /web/up.txt    -X PUT --data-binary hi
    Should Be Equal    ${code}    403
    ${code} =    Files status    /web/b.txt    -X MOVE -H 'Destination: https://${TEST_HOST}/files/web/c.txt'
    Should Be Equal    ${code}    403

Nothing can be deleted without the account
    ${code} =    HTTP status    /files/web/b.txt    -X DELETE
    Should Be Equal    ${code}    401

A share link opens one file without the account
    Downloads file    web/shared.txt    shared
    ${token} =    Execute Command
    ...    curl -sk -H 'Host: ${TEST_HOST}' -u '${ADMIN_USER}:${ADMIN_PASSWORD}' '${URL}/files/web/shared.txt?tokengen'
    Should Not Be Empty    ${token}
    ${content} =    Execute Command
    ...    curl -sk -H 'Host: ${TEST_HOST}' '${URL}/files/web/shared.txt?token=${token}'
    Should Be Equal    ${content}    shared
    ${code} =    HTTP status    /files/web/b.txt?token=${token}
    Should Be Equal    ${code}    401

The user name can be changed
    Configure the user name    ${NEW_USER}
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Should Be Equal    ${config}[admin_username]    ${NEW_USER}
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Files answer    200    /    ${NEW_USER}
    ${code} =    Files status    /
    Should Be Equal    ${code}    401
    Wait Until Keyword Succeeds    60 seconds    2 seconds    WebUI answers    204    ${NEW_USER}
    ${code} =    WebUI login status    ${ADMIN_USER}    ${ADMIN_PASSWORD}
    Should Be Equal    ${code}    401
    Wait Until Keyword Succeeds    60 seconds    2 seconds    Rsync answers    0    ${NEW_USER}
    ${rc}    ${out} =    Rsync    /root/qbt-ci-rename-old/
    Should Not Be Equal As Integers    ${rc}    0
    Should Contain    ${out}    Permission denied
    [Teardown]    Configure the user name    ${ADMIN_USER}
