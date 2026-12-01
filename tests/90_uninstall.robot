*** Settings ***
Library    SSHLibrary
Resource    qbittorrent.resource

*** Test Cases ***
Remove qbittorrent
    ${rc} =    Execute Command    remove-module --no-preserve ${module_id}
    ...    return_rc=True    return_stdout=False
    Should Be Equal As Integers    ${rc}    0

The firewall service is gone
    ${out} =    Execute Command    firewall-cmd --list-services
    Should Not Contain    ${out}    ${module_id}

Clean the test files
    Execute Command    rm -rf /root/qbt-ci-*
