# Privileged access review: who holds admin rights (nested), and which of those accounts break the rules.
param([string]$Label = 'before')
$ErrorActionPreference = 'Stop'
. C:\Lab\scripts\_common.ps1
$privGroups = 'Domain Admins','Enterprise Admins','Schema Admins','Administrators','Account Operators','Backup Operators','Server Operators','Print Operators'
$rows = foreach ($g in $privGroups) {
  foreach ($m in Get-ADGroupMember $g -Recursive | Where-Object objectClass -eq 'user') {
    $u = Get-ADUser $m -Properties Enabled, PasswordNeverExpires, ServicePrincipalName, LastLogonDate, DistinguishedName, Description
    $issues = @()
    if ($u.SamAccountName -eq 'Administrator') { $issues += 'Built-in (break-glass): vault password, monitor use' }
    else {
      if ($u.SamAccountName -like 'svc-*') { $issues += 'Service account holds admin rights' }
      elseif ($u.SamAccountName -notlike 'adm-*') { $issues += 'Daily-use account holds admin rights' }
      if (-not $u.Enabled) { $issues += 'Disabled but still privileged' }
      if ($u.ServicePrincipalName) { $issues += 'Has SPN (Kerberoastable) in a privileged group' }
      if ($u.PasswordNeverExpires) { $issues += 'Password never expires' }
      if ($g -in 'Account Operators','Backup Operators','Server Operators','Print Operators') { $issues += "Member of legacy built-in group $g" }
    }
    [pscustomobject]@{ Group=$g; Account=$u.SamAccountName; Enabled=$u.Enabled; Findings=($issues -join '; ') }
  }
}
$rows | Sort-Object Group, Account | Format-Table -AutoSize -Wrap | Out-String -Width 220
$rows | Export-Csv "C:\Lab\reports\privileged-access-review-$Label.csv" -NoTypeInformation
$flagged = @($rows | Where-Object { $_.Findings -and $_.Account -ne 'Administrator' })
"Privileged memberships: $($rows.Count) | accounts: $(($rows.Account | Sort-Object -Unique).Count) | flagged memberships: $($flagged.Count) | flagged accounts: $(($flagged.Account | Sort-Object -Unique).Count)"
# adminCount leftovers: accounts once protected by AdminSDHolder but no longer in a privileged group
$current = $rows.Account | Sort-Object -Unique
$orphanAdmin = Get-ADUser -Filter 'adminCount -eq 1' -Properties adminCount | Where-Object { $_.SamAccountName -notin $current -and $_.SamAccountName -ne 'krbtgt' }
"adminCount=1 leftovers (no longer privileged): $(@($orphanAdmin).Count) $(($orphanAdmin.SamAccountName) -join ', ')"
