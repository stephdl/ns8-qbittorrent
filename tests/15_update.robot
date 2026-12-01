*** Settings ***
Library    SSHLibrary
Resource    qbittorrent.resource
# Runs only in the update scenario. 10_install installed the stable release of the
# stephdl forge: move it to the image under test and check nothing set or saved is lost.
Suite Setup    Skip If    '${SCENARIO}' != 'update'    scenario is ${SCENARIO}, nothing to update

*** Keywords ***
The account opens the WebUI
    ${cookie} =    Log in to the WebUI

The file opens
    ${code} =    Files status    /update/kept.txt
    Should Be Equal    ${code}    200

*** Test Cases ***
Record the module before the update
    ${image} =    Module environment    IMAGE_URL
    Should Not Be Equal    ${image}    ${IMAGE_URL}    the stable release must not be the image under test
    Downloads file    update/kept.txt    kept
    Add the CI torrent
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    Set Suite Variable    ${config_before}    ${config}
    ${key} =    SSH host key
    Set Suite Variable    ${host_key_before}    ${key}

Update qbittorrent to the image under test
    ${rc} =    Execute Command
    ...    api-cli run update-module --data '{"force":true,"module_url":"${IMAGE_URL}","instances":["${module_id}"]}'
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0
    ${image} =    Module environment    IMAGE_URL
    Should Be Equal    ${image}    ${IMAGE_URL}
    Wait Until Keyword Succeeds    90 seconds    3 seconds    Services are active

The settings survive the update
    ${config} =    Run task    module/${module_id}/get-configuration    {}
    # Only the keys of the stable release: a new release may add settings
    # Robot variables are not visible inside a comprehension body: map() reads them outside it
    ${changed} =    Evaluate    [k for k, old, new in zip($config_before.keys(), $config_before.values(), map($config.get, $config_before)) if old != new]
    Should Be Empty    ${changed}

The account still opens the WebUI and the files
    Wait Until Keyword Succeeds    60 seconds    3 seconds    The account opens the WebUI
    # dufs may answer a few seconds after the WebUI
    Wait Until Keyword Succeeds    60 seconds    3 seconds    The file opens

The downloads and the torrent list survive the update
    ${content} =    Execute Command    runagent -m ${module_id} podman exec qbittorrent-app cat /downloads/update/kept.txt
    Should Be Equal    ${content}    kept
    The CI torrent is listed

rsync keeps its host key and its access
    # A new host key would make every rsync client refuse the server
    ${key} =    SSH host key
    Should Be Equal    ${key}    ${host_key_before}
    Execute Command    rm -rf /root/qbt-ci-updated/
    ${rc}    ${out} =    Rsync    /root/qbt-ci-updated/
    Should Be Equal As Integers    ${rc}    0    ${out}
    ${content} =    Execute Command    cat /root/qbt-ci-updated/update/kept.txt
    Should Be Equal    ${content}    kept
