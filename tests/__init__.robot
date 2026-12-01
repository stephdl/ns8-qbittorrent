*** Settings ***
Library           SSHLibrary

*** Variables ***
${SSH_KEYFILE}    %{HOME}/.ssh/id_ecdsa

*** Keywords ***
Connect to the node
    Open Connection   ${NODE_ADDR}
    Login With Public Key    root    ${SSH_KEYFILE}
    ${output} =    Execute Command    systemctl is-system-running  --wait
    Should Be True    '${output}' == 'running' or '${output}' == 'degraded'
    # The rsync tests run the client on the node: the Debian image lacks it
    ${rc} =    Execute Command
    ...    command -v rsync || { command -v apt-get && apt-get -q update && apt-get -qy install rsync; } || dnf -qy install rsync
    ...    return_stdout=False    return_rc=True
    Should Be Equal As Integers    ${rc}    0

*** Settings ***
Suite Setup       Connect to the Node
