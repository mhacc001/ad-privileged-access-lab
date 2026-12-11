# Joiner / Mover / Leaver automation driven by the HR roster. -Apply makes changes; without it, dry run only.
param([ValidateSet('Joiner','Mover','Leaver')][string]$Mode, [switch]$Apply)
$ErrorActionPreference = 'Stop'
. C:\Lab\scripts\_common.ps1
$tag = if ($Apply) { 'APPLY' } else { 'DRY-RUN' }
"[$tag] $Mode"
switch ($Mode) {
 'Joiner' {
  foreach ($r in $Roster | Where-Object Status -eq 'Active') {
    if (Get-ADUser -Filter "SamAccountName -eq '$($r.SamAccountName)'") { continue }
    $groups = Get-RoleGroups $r.Department $r.Title
    "  + create $($r.SamAccountName) in $($r.Department) as $($r.Title); groups: $($groups -join ', ')"
    if ($Apply) {
      $p = @{ SamAccountName=$r.SamAccountName; Name="$($r.FirstName) $($r.LastName)"; GivenName=$r.FirstName; Surname=$r.LastName
              UserPrincipalName="$($r.SamAccountName)@contoso.lab"; Path="OU=$($r.Department),$UsersOU"; Department=$r.Department
              Title=$r.Title; EmployeeID=$r.EmployeeID; Enabled=$true; ChangePasswordAtLogon=$true
              AccountPassword=(ConvertTo-SecureString (New-LabPassword) -AsPlainText -Force) }
      New-ADUser @p
      $groups | ForEach-Object { Add-ADGroupMember $_ -Members $r.SamAccountName }
      Write-LabLog 'Joiner' $r.SamAccountName ("groups: " + ($groups -join ';'))
    }
  }
  if ($Apply) { foreach ($r in $Roster | Where-Object { $_.Manager }) {
      if (Get-ADUser -Filter "SamAccountName -eq '$($r.SamAccountName)'") { Set-ADUser $r.SamAccountName -Manager $r.Manager -EmployeeID $r.EmployeeID } } }
 }
 'Mover' {
  foreach ($m in Import-Csv C:\Lab\data\hr_moves.csv) {
    $u = Get-ADUser $m.SamAccountName -Properties Department, Title, MemberOf
    $old = Get-RoleGroups $u.Department $u.Title
    $new = Get-RoleGroups $m.NewDepartment $m.NewTitle
    $remove = $old | Where-Object { $_ -notin $new }; $add = $new | Where-Object { $_ -notin $old }
    "  ~ move $($m.SamAccountName): $($u.Department)/$($u.Title) -> $($m.NewDepartment)/$($m.NewTitle); remove: $($remove -join ', '); add: $($add -join ', ')"
    if ($Apply) {
      $remove | ForEach-Object { Remove-ADGroupMember $_ -Members $m.SamAccountName -Confirm:$false }
      $add    | ForEach-Object { Add-ADGroupMember $_ -Members $m.SamAccountName }
      $mgr = ($Roster | Where-Object { $_.Department -eq $m.NewDepartment -and $_.Title -like '*Manager' }).SamAccountName
      Set-ADUser $m.SamAccountName -Department $m.NewDepartment -Title $m.NewTitle -Manager $mgr
      Move-ADObject $u.DistinguishedName -TargetPath "OU=$($m.NewDepartment),$UsersOU"
      Write-LabLog 'Mover' $m.SamAccountName ("removed: " + ($remove -join ';') + " | added: " + ($add -join ';'))
    }
  }
 }
 'Leaver' {
  foreach ($r in $Roster | Where-Object Status -eq 'Terminated') {
    $u = Get-ADUser -Filter "SamAccountName -eq '$($r.SamAccountName)'" -Properties MemberOf, Enabled
    if (-not $u) { continue }
    $groups = $u.MemberOf | ForEach-Object { (Get-ADGroup $_).Name }
    "  - offboard $($r.SamAccountName) (terminated $($r.TermDate)): snapshot $($groups.Count) groups, disable, strip groups, move to Disabled-Users"
    if ($Apply) {
      [pscustomobject]@{ User=$r.SamAccountName; TermDate=$r.TermDate; Groups=($groups -join ';'); Snapshot=(Get-Date).ToString('s') } |
        Export-Csv C:\Lab\logs\leaver-access-snapshot.csv -Append -NoTypeInformation
      Disable-ADAccount $r.SamAccountName
      Set-ADAccountPassword $r.SamAccountName -Reset -NewPassword (ConvertTo-SecureString (New-LabPassword) -AsPlainText -Force)
      $groups | ForEach-Object { Remove-ADGroupMember $_ -Members $r.SamAccountName -Confirm:$false }
      Set-ADUser $r.SamAccountName -Description "Terminated $($r.TermDate) - offboarded $(Get-Date -Format yyyy-MM-dd)" -Manager $null
      Move-ADObject $u.DistinguishedName -TargetPath $DisabledOU
      Write-LabLog 'Leaver' $r.SamAccountName ("removed groups: " + ($groups -join ';'))
    }
  }
 }
}
