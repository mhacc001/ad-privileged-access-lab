# Account hygiene: compare AD with the HR roster and flag accounts that should not have access.
param([string]$Label = 'before')
$ErrorActionPreference = 'Stop'
. C:\Lab\scripts\_common.ps1
$hr = @{}; $Roster | ForEach-Object { $hr[$_.SamAccountName] = $_ }
$users = Get-ADUser -Filter * -SearchBase "OU=Contoso,$DN" -Properties Enabled, Manager, MemberOf, PasswordNeverExpires, LastLogonDate, whenCreated, Description
$parked = 0
$rows = foreach ($u in $users) {
  $f = @(); $kind = if ($u.SamAccountName -like 'svc-*') { 'Service' } elseif ($u.SamAccountName -like 'adm-*') { 'Admin' } else { 'Person' }
  $h = $hr[$u.SamAccountName]
  if ($kind -eq 'Person') {
    if (-not $h -and $u.Enabled) { $f += 'Orphaned (not in HR)' }
    elseif (-not $h) { $parked++ }
    elseif ($h.Status -eq 'Terminated' -and $u.Enabled) { $f += "Terminated $($h.TermDate) but enabled" }
    if ($u.Enabled -and $h -and $h.Manager -and -not $u.Manager) { $f += 'No manager set' }
  }
  if (-not $u.Enabled -and $u.MemberOf.Count -gt 0) { $f += "Disabled but in $($u.MemberOf.Count) group(s)" }
  if ($u.PasswordNeverExpires) { $f += $(if ($kind -eq 'Service') { 'Service account password never rotates (move to gMSA)' } else { 'Password never expires' }) }
  if ($u.Enabled -and -not $u.LastLogonDate -and $u.whenCreated -lt (Get-Date).AddDays(-30)) { $f += 'Never logged on (30+ days)' }
  [pscustomobject]@{ Account=$u.SamAccountName; Type=$kind; Enabled=$u.Enabled; Groups=$u.MemberOf.Count; Findings=($f -join '; ') }
}
$flag = @($rows | Where-Object Findings)
$flag | Sort-Object Account | Format-Table -AutoSize -Wrap | Out-String -Width 200
$rows | Export-Csv "C:\Lab\reports\account-hygiene-$Label.csv" -NoTypeInformation
"Accounts reviewed: $($rows.Count) | flagged: $($flag.Count) ($([math]::Round(100*$flag.Count/$rows.Count,1))%)"
function N($p) { @($flag | Where-Object Findings -like $p).Count }
"  orphaned: $(N '*Orphaned*') | terminated-but-enabled: $(N '*Terminated*') | disabled-with-groups: $(N '*Disabled but*') | no manager: $(N '*No manager*') | non-rotating passwords: $(N '*never*')"
"  orphans already disabled and parked for deletion review: $parked"
