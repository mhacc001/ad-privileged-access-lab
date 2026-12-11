# Prove least privilege: helpdesk (fshaw) can reset a user's password but can no longer touch admin groups.
$ErrorActionPreference = 'Stop'
. C:\Lab\scripts\_common.ps1
$tmp = New-LabPassword
Set-ADAccountPassword fshaw -Reset -NewPassword (ConvertTo-SecureString $tmp -AsPlainText -Force)
$cred = New-Object PSCredential ('CONTOSO\fshaw', (ConvertTo-SecureString $tmp -AsPlainText -Force))
$tests = @(
  @{ Name='Reset password for mkerr (Sales user)';   Expect='Allowed'; Do={ Set-ADAccountPassword mkerr -Reset -NewPassword (ConvertTo-SecureString (New-LabPassword) -AsPlainText -Force) -Credential $cred } },
  @{ Name='Unlock jsloan (Sales user)';              Expect='Allowed'; Do={ Unlock-ADAccount jsloan -Credential $cred } },
  @{ Name='Add self to Domain Admins';               Expect='Denied';  Do={ Add-ADGroupMember 'Domain Admins' -Members fshaw -Credential $cred } },
  @{ Name='Reset password for adm-ehayes (Tier 0)';  Expect='Denied';  Do={ Set-ADAccountPassword adm-ehayes -Reset -NewPassword (ConvertTo-SecureString (New-LabPassword) -AsPlainText -Force) -Credential $cred } },
  @{ Name='Disable aneal (no right to disable)';     Expect='Denied';  Do={ Disable-ADAccount aneal -Credential $cred } }
)
$rows = foreach ($t in $tests) {
  try { & $t.Do; $got = 'Allowed' } catch { $got = 'Denied' }
  [pscustomobject]@{ Test=$t.Name; Expected=$t.Expect; Result=$got; Pass=$(if ($got -eq $t.Expect) {'PASS'} else {'FAIL'}) }
}
$rows | Format-Table -AutoSize | Out-String -Width 160
$rows | Export-Csv C:\Lab\reports\delegation-test.csv -NoTypeInformation
"Passed $(@($rows | ? Pass -eq 'PASS').Count) / $($rows.Count) as user CONTOSO\fshaw"
Set-ADAccountPassword fshaw -Reset -NewPassword (ConvertTo-SecureString (New-LabPassword) -AsPlainText -Force)   # discard the test password
