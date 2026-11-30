*** Settings ***
Library    SSHLibrary
Resource    qbittorrent.resource

*** Test Cases ***
The WebUI accepts the admin password
    ${cookie} =    Log in to the WebUI
    Set Suite Variable    ${cookie}

The WebUI rejects a wrong password
    ${out} =    Execute Command
    ...    curl -sk -o /dev/null -w '\%{http_code}' -X POST -H 'Host: ${TEST_HOST}' -H 'Origin: https://${TEST_HOST}' --data-urlencode username=admin --data-urlencode password=wrong ${URL}/api/v2/auth/login
    Should Be Equal    ${out}    401

The files need a session
    ${out} =    Execute Command    curl -sk -o /dev/null -w '\%{http_code} \%{redirect_url}' -H 'Host: ${TEST_HOST}' ${URL}/files/
    Should Be Equal    ${out}    302 ${URL}/

The files open from a cluster-admin link
    # The browser sends these on a click from another host of the same site:
    # qBittorrent CSRF check must not see them.
    ${code} =    HTTP status    /files/
    ...    -b '${cookie}' -H 'Sec-Fetch-Site: same-site' -H 'Referer: https://cluster.ns8-ci.test/cluster-admin/'
    Should Be Equal    ${code}    200

A file can be downloaded and deleted
    Downloads file    web/a.txt    hello
    ${code} =    HTTP status    /files/web/a.txt    -b '${cookie}'
    Should Be Equal    ${code}    200
    ${code} =    HTTP status    /files/web?zip    -b '${cookie}'
    Should Be Equal    ${code}    200
    ${code} =    HTTP status    /files/web/a.txt    -b '${cookie}' -X DELETE
    Should Be Equal    ${code}    204

The files cannot be uploaded or renamed
    Downloads file    web/b.txt    hello
    ${code} =    HTTP status    /files/web/up.txt    -b '${cookie}' -X PUT --data-binary hi
    Should Be Equal    ${code}    403
    ${code} =    HTTP status    /files/web/b.txt    -b '${cookie}' -X MOVE -H 'Destination: https://${TEST_HOST}/files/web/c.txt'
    Should Be Equal    ${code}    403

Nothing can be deleted without a session
    ${code} =    HTTP status    /files/web/b.txt    -X DELETE
    Should Be Equal    ${code}    302
