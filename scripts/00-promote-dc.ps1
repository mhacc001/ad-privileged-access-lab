# Promote DC01 to the first domain controller of a new forest: contoso.lab (NetBIOS CONTOSO)
param([Parameter(Mandatory)][string]$DsrmPassword)
$ErrorActionPreference = 'Stop'
if ((Get-WmiObject Win32_ComputerSystem).PartOfDomain) { "Already a domain member: $((Get-WmiObject Win32_ComputerSystem).Domain)"; exit 0 }
Import-Module ADDSDeployment
Install-ADDSForest -DomainName 'contoso.lab' -DomainNetbiosName 'CONTOSO' `
  -SafeModeAdministratorPassword (ConvertTo-SecureString $DsrmPassword -AsPlainText -Force) `
  -InstallDns -Force -NoRebootOnCompletion | Select-Object Status, Message
"Promotion staged; rebooting."
Restart-Computer -Force
