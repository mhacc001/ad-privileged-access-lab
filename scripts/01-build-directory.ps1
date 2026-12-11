# Build the directory structure: tiered OUs, role and resource groups, password + lockout policy, GPOs.
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory, GroupPolicy
$dn = (Get-ADDomain).DistinguishedName
function Ensure-OU($name, $path) {
  if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$name'" -SearchBase $path -SearchScope OneLevel -ErrorAction SilentlyContinue)) {
    New-ADOrganizationalUnit -Name $name -Path $path -ProtectedFromAccidentalDeletion $true }
  "OU=$name,$path" }
$corp   = Ensure-OU 'Contoso' $dn
$users  = Ensure-OU 'Users' $corp
foreach ($d in 'Finance','HR','Sales','Engineering','IT') { Ensure-OU $d $users | Out-Null }
$groups = Ensure-OU 'Groups' $corp
$roleOU = Ensure-OU 'Role' $groups
$resOU  = Ensure-OU 'Resource' $groups
$admin  = Ensure-OU 'Admin' $corp
$t0 = Ensure-OU 'Tier0-Accounts' $admin
$t1 = Ensure-OU 'Tier1-Accounts' $admin
$adminGroups = Ensure-OU 'Admin-Groups' $admin
$svc    = Ensure-OU 'Service-Accounts' $corp
$disabled = Ensure-OU 'Disabled-Users' $corp

$roleGroups = 'GG_All_Staff','GG_VPN_Users','GG_Finance','GG_HR','GG_Sales','GG_Engineering','GG_IT'
$resGroups  = 'DL_Finance_Share_RW','DL_HR_Share_RW','DL_CRM_Users','DL_Source_Repo_RW','DL_IT_Tools',
              'DL_AP_Payments_Approve','DL_AP_Vendor_Create','DL_Server_Logon','DL_Finance_Reports','DL_HR_Reports'
foreach ($g in $roleGroups) { if (-not (Get-ADGroup -Filter "Name -eq '$g'")) { New-ADGroup $g -GroupScope Global -GroupCategory Security -Path $roleOU -Description 'Role group (who you are)' } }
foreach ($g in $resGroups)  { if (-not (Get-ADGroup -Filter "Name -eq '$g'")) { New-ADGroup $g -GroupScope DomainLocal -GroupCategory Security -Path $resOU -Description 'Resource group (what you can reach)' } }
foreach ($g in 'Tier0-Admins','Tier1-Server-Admins','Helpdesk-Password-Reset') {
  if (-not (Get-ADGroup -Filter "Name -eq '$g'")) { New-ADGroup $g -GroupScope Global -GroupCategory Security -Path $adminGroups -Description 'Admin role group' } }

# Domain password + lockout policy
Set-ADDefaultDomainPasswordPolicy -Identity (Get-ADDomain).DNSRoot -MinPasswordLength 12 -ComplexityEnabled $true `
  -PasswordHistoryCount 12 -MaxPasswordAge (New-TimeSpan -Days 180) -LockoutThreshold 5 `
  -LockoutDuration (New-TimeSpan -Minutes 30) -LockoutObservationWindow (New-TimeSpan -Minutes 30)
# Stricter fine-grained policy for admin accounts
if (-not (Get-ADFineGrainedPasswordPolicy -Filter "Name -eq 'FGPP-Admins'")) {
  New-ADFineGrainedPasswordPolicy -Name 'FGPP-Admins' -Precedence 10 -MinPasswordLength 16 -ComplexityEnabled $true `
    -PasswordHistoryCount 24 -MaxPasswordAge (New-TimeSpan -Days 90) -LockoutThreshold 3 `
    -LockoutDuration (New-TimeSpan -Minutes 60) -LockoutObservationWindow (New-TimeSpan -Minutes 60) -ReversibleEncryptionEnabled $false }
Add-ADFineGrainedPasswordPolicySubject 'FGPP-Admins' -Subjects 'Tier0-Admins','Tier1-Server-Admins'

# GPO: screen lock after 10 min for all staff
$gpo = Get-GPO -Name 'Contoso - Screen Lock' -ErrorAction SilentlyContinue
if (-not $gpo) { $gpo = New-GPO -Name 'Contoso - Screen Lock' -Comment 'Lock idle sessions after 10 minutes' }
Set-GPRegistryValue -Name $gpo.DisplayName -Key 'HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop' -ValueName 'ScreenSaveActive' -Type String -Value '1' | Out-Null
Set-GPRegistryValue -Name $gpo.DisplayName -Key 'HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop' -ValueName 'ScreenSaverIsSecure' -Type String -Value '1' | Out-Null
Set-GPRegistryValue -Name $gpo.DisplayName -Key 'HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop' -ValueName 'ScreenSaveTimeOut' -Type String -Value '600' | Out-Null
if (-not (Get-GPInheritance -Target $users).GpoLinks.DisplayName -contains $gpo.DisplayName) { New-GPLink -Name $gpo.DisplayName -Target $users -ErrorAction SilentlyContinue | Out-Null }

"=== OU tree ==="
Get-ADOrganizationalUnit -Filter * -SearchBase $corp | Sort-Object DistinguishedName | ForEach-Object { ($_.DistinguishedName -replace ",$dn",'' -replace 'OU=','') }
"=== Groups ==="
Get-ADGroup -Filter * -SearchBase $corp | Sort-Object Name | Format-Table Name, GroupScope, @{n='OU';e={($_.DistinguishedName -split ',')[1] -replace 'OU=',''}} -AutoSize | Out-String -Width 160
"=== Default domain password policy ==="
Get-ADDefaultDomainPasswordPolicy | Format-List MinPasswordLength, ComplexityEnabled, PasswordHistoryCount, MaxPasswordAge, LockoutThreshold, LockoutDuration | Out-String
"=== Fine-grained policy for admins ==="
Get-ADFineGrainedPasswordPolicy 'FGPP-Admins' | Format-List Name, MinPasswordLength, MaxPasswordAge, LockoutThreshold, AppliesTo | Out-String -Width 200
"=== GPO links on Contoso\Users ==="
(Get-GPInheritance -Target $users).GpoLinks | Format-Table DisplayName, Enabled, Enforced -AutoSize | Out-String
