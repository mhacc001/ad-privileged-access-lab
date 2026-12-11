# Recreate the "inherited" directory a new IAM analyst walks into: terminated users still enabled,
# orphaned accounts, daily-use accounts with Domain Admin, a service account with DA + SPN, stale admin leftovers.
$ErrorActionPreference = 'Stop'
. C:\Lab\scripts\_common.ps1
function New-Seed($sam, $first, $last, $ou, $dept, $title, $desc) {
  if (-not (Get-ADUser -Filter "SamAccountName -eq '$sam'")) {
    New-ADUser -SamAccountName $sam -Name "$first $last" -GivenName $first -Surname $last -UserPrincipalName "$sam@contoso.lab" `
      -Path $ou -Department $dept -Title $title -Description $desc -Enabled $true `
      -AccountPassword (ConvertTo-SecureString (New-LabPassword) -AsPlainText -Force) }
}
# 1. Employees HR has terminated, still enabled with their access (nobody ran offboarding)
foreach ($r in $Roster | Where-Object Status -eq 'Terminated') {
  New-Seed $r.SamAccountName $r.FirstName $r.LastName "OU=$($r.Department),$UsersOU" $r.Department $r.Title 'Legacy account'
  Get-RoleGroups $r.Department $r.Title | ForEach-Object { Add-ADGroupMember $_ -Members $r.SamAccountName }
}
# 2. Orphaned accounts: in AD, not in HR
New-Seed 'temp.contractor' 'Temp' 'Contractor' "OU=IT,$UsersOU" 'IT' 'Contractor' 'Summer contractor 2025'
Add-ADGroupMember 'GG_IT' -Members 'temp.contractor'; Add-ADGroupMember 'DL_IT_Tools' -Members 'temp.contractor'
New-Seed 'test.user' 'Test' 'User' "OU=Finance,$UsersOU" 'Finance' 'Test' 'Created for app testing'
Add-ADGroupMember 'DL_Finance_Share_RW' -Members 'test.user'
# 3. Privileged access problems
New-Seed 'ehayes' 'Eli' 'Hayes' "OU=IT,$UsersOU" 'IT' 'IT Manager' 'Daily-use account'
New-Seed 'ayork' 'Aria' 'York' "OU=IT,$UsersOU" 'IT' 'Systems Administrator' 'Daily-use account'
Add-ADGroupMember 'Domain Admins' -Members 'ehayes','ayork'          # daily accounts with DA
New-Seed 'svc-backup' 'svc' 'backup' "OU=Service-Accounts,OU=Contoso,$DN" 'IT' 'Service account' 'Backup job'
Set-ADUser 'svc-backup' -PasswordNeverExpires $true -ServicePrincipalNames @{Add='backupsvc/dc01.contoso.lab'}
Add-ADGroupMember 'Domain Admins' -Members 'svc-backup'               # SPN + DA = kerberoastable domain admin
New-Seed 'svc-sql' 'svc' 'sql' "OU=Service-Accounts,OU=Contoso,$DN" 'IT' 'Service account' 'SQL service'
Set-ADUser 'svc-sql' -PasswordNeverExpires $true -ServicePrincipalNames @{Add='MSSQLSvc/sql01.contoso.lab:1433'}
New-Seed 'adm-oldadmin' 'adm' 'oldadmin' "OU=Tier0-Accounts,OU=Admin,OU=Contoso,$DN" 'IT' 'Former admin' 'Former IT admin (left 2025)'
Add-ADGroupMember 'Administrators' -Members 'adm-oldadmin'; Disable-ADAccount 'adm-oldadmin'   # disabled but still privileged
New-Seed 'fshaw' 'Felix' 'Shaw' "OU=IT,$UsersOU" 'IT' 'Service Desk Analyst' 'Daily-use account'
Add-ADGroupMember 'Account Operators' -Members 'fshaw'               # helpdesk in a built-in privileged group
foreach ($sam in 'ehayes','ayork','fshaw') { $r = $Roster | Where-Object SamAccountName -eq $sam; Get-RoleGroups $r.Department $r.Title | ForEach-Object { Add-ADGroupMember $_ -Members $sam } }
# 4. Proper tiered admin accounts (the target model)
New-Seed 'adm-ehayes' 'adm' 'ehayes' "OU=Tier0-Accounts,OU=Admin,OU=Contoso,$DN" 'IT' 'Tier 0 admin' 'Admin account for ehayes'
Add-ADGroupMember 'Tier0-Admins' -Members 'adm-ehayes'; Add-ADGroupMember 'Domain Admins' -Members 'Tier0-Admins'
New-Seed 'adm-ayork' 'adm' 'ayork' "OU=Tier1-Accounts,OU=Admin,OU=Contoso,$DN" 'IT' 'Tier 1 admin' 'Server admin account for ayork'
Add-ADGroupMember 'Tier1-Server-Admins' -Members 'adm-ayork'
"Seeded legacy state:"
Get-ADUser -Filter * -SearchBase "OU=Contoso,$DN" -Properties Description, Enabled | Sort-Object SamAccountName |
  Format-Table SamAccountName, Enabled, Description -AutoSize | Out-String -Width 160
