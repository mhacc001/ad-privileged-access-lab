# Remove excessive privileges found by the review. Each daily-use admin keeps a separate adm- account instead.
param([switch]$Apply)
$ErrorActionPreference = 'Stop'
. C:\Lab\scripts\_common.ps1
$plan = @(
  @{ Group='Domain Admins'; Account='ehayes'; Why='Daily account; uses adm-ehayes (Tier 0) for admin work' },
  @{ Group='Domain Admins'; Account='ayork'; Why='Daily account; server work needs Tier 1 only via adm-ayork' },
  @{ Group='Domain Admins'; Account='svc-backup'; Why='Service account does not need DA; Kerberoastable with SPN' },
  @{ Group='Administrators'; Account='adm-oldadmin'; Why='Disabled former admin still in Administrators' },
  @{ Group='Account Operators'; Account='fshaw'; Why='Helpdesk gets delegated password reset instead of Account Operators' }
)
foreach ($p in $plan) {
  "$(if($Apply){'REMOVE'}else{'WOULD REMOVE'}) $($p.Account) from $($p.Group) - $($p.Why)"
  if ($Apply) { Remove-ADGroupMember $p.Group -Members $p.Account -Confirm:$false; Write-LabLog 'PrivRemediation' $p.Account "removed from $($p.Group): $($p.Why)" }
}
if ($Apply) {
  # Least-privilege replacement for helpdesk: delegate password reset on the Users OU only
  Add-ADGroupMember 'Helpdesk-Password-Reset' -Members 'fshaw','istone','lpage'
  $grp = New-Object System.Security.Principal.SecurityIdentifier (Get-ADGroup 'Helpdesk-Password-Reset').SID
  $acl = Get-Acl "AD:$UsersOU"
  $userGuid = [Guid]'bf967aba-0de6-11d0-a285-00aa003049e2'          # user object
  $resetGuid = [Guid]'00299570-246d-11d0-a768-00aa006e0529'         # Reset Password extended right
  $pwdLastSet = [Guid]'bf967a0a-0de6-11d0-a285-00aa003049e2'        # pwdLastSet (force change at next logon)
  $lockout = [Guid]'28630ebf-41d5-11d1-a9c1-0000f80367c1'           # lockoutTime (unlock)
  $acl.AddAccessRule((New-Object System.DirectoryServices.ActiveDirectoryAccessRule $grp,'ExtendedRight','Allow',$resetGuid,'Descendents',$userGuid))
  $acl.AddAccessRule((New-Object System.DirectoryServices.ActiveDirectoryAccessRule $grp,'ReadProperty,WriteProperty','Allow',$pwdLastSet,'Descendents',$userGuid))
  $acl.AddAccessRule((New-Object System.DirectoryServices.ActiveDirectoryAccessRule $grp,'ReadProperty,WriteProperty','Allow',$lockout,'Descendents',$userGuid))
  Set-Acl "AD:$UsersOU" $acl
  "Delegated Reset Password + Unlock on OU=Users to Helpdesk-Password-Reset (fshaw, istone, lpage)"
  # Service account: reset password and leave PasswordNeverExpires only where justified
  Set-ADUser 'svc-backup' -Description 'Backup job - removed from DA, needs Backup Operators-equivalent on file servers only'
  # Clear stale adminCount so AdminSDHolder no longer locks the ACLs of de-privileged accounts
  # and turn ACL inheritance back on (AdminSDHolder had switched it off)
  foreach ($a in 'ehayes','ayork','svc-backup','fshaw','adm-oldadmin') {
    $u = Get-ADUser $a; Set-ADUser $a -Clear adminCount
    $ua = Get-Acl "AD:$($u.DistinguishedName)"; $ua.SetAccessRuleProtection($false, $true); Set-Acl "AD:$($u.DistinguishedName)" $ua }
  "Cleared adminCount and restored ACL inheritance on de-privileged accounts"
}

# Orphaned accounts (in AD, not in HR): no owner, so snapshot access, disable and park them for 30 days, then delete
$hr = $Roster.SamAccountName
$orphans = Get-ADUser -Filter 'Enabled -eq $true' -SearchBase $UsersOU -Properties MemberOf | Where-Object { $_.SamAccountName -notin $hr }
foreach ($o in $orphans) {
  $groups = @($o.MemberOf | ForEach-Object { (Get-ADGroup $_).Name })
  "$(if($Apply){'DISABLE'}else{'WOULD DISABLE'}) orphan $($o.SamAccountName) (groups: $($groups -join ', ')) - not in HR, no owner"
  if ($Apply) {
    $groups | ForEach-Object { [pscustomobject]@{ User=$o.SamAccountName; Group=$_; Date=(Get-Date).ToString('s') } } |
      Export-Csv C:\Lab\reports\orphan-access-snapshot.csv -Append -NoTypeInformation
    $groups | ForEach-Object { Remove-ADGroupMember $_ -Members $o.SamAccountName -Confirm:$false }
    Disable-ADAccount $o; Set-ADUser $o -Description "Orphan - disabled $((Get-Date).ToString('yyyy-MM-dd')), delete after 30 days if no owner claims it"
    Move-ADObject $o.DistinguishedName -TargetPath $DisabledOU
    Write-LabLog 'OrphanDisable' $o.SamAccountName "not in HR; removed from $($groups.Count) groups; disabled"
  }
}
