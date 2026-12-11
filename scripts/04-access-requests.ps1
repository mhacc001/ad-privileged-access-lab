# Access request workflow: a request is fulfilled only if the approver is the requester's manager
# (from HR) and nobody approves their own request. Privileged groups are never granted through this queue.
param([switch]$Apply)
$ErrorActionPreference = 'Stop'
. C:\Lab\scripts\_common.ps1
$privileged = 'Domain Admins','Enterprise Admins','Schema Admins','Administrators','Account Operators','Backup Operators','Server Operators','Tier0-Admins','Tier1-Server-Admins'
$results = foreach ($q in Import-Csv C:\Lab\data\access_requests.csv) {
  $emp = $Roster | Where-Object SamAccountName -eq $q.SamAccountName
  $decision = 'Approved'; $reason = 'Approved by manager'
  if (-not $emp) { $decision = 'Rejected'; $reason = 'Requester not in HR roster' }
  elseif ($q.Group -in $privileged) { $decision = 'Rejected'; $reason = 'Privileged group: use the separate admin-account process' }
  elseif ($q.Approver -eq $q.SamAccountName) { $decision = 'Rejected'; $reason = 'Self-approval not allowed' }
  elseif ($q.Approver -ne $emp.Manager) { $decision = 'Rejected'; $reason = "Approver $($q.Approver) is not the manager ($($emp.Manager))" }
  elseif (-not (Get-ADGroup -Filter "Name -eq '$($q.Group)'")) { $decision = 'Rejected'; $reason = 'Group does not exist' }
  elseif ((Get-ADGroupMember $q.Group).SamAccountName -contains $q.SamAccountName) { $decision = 'No change'; $reason = 'User already has this access' }
  # separation of duties: vendor create + payment approve
  if ($decision -eq 'Approved' -and $q.Group -in 'DL_AP_Vendor_Create','DL_AP_Payments_Approve') {
    $other = if ($q.Group -eq 'DL_AP_Vendor_Create') { 'DL_AP_Payments_Approve' } else { 'DL_AP_Vendor_Create' }
    if ((Get-ADGroupMember $other).SamAccountName -contains $q.SamAccountName) { $decision = 'Rejected'; $reason = "SoD conflict with $other" } }
  if ($decision -eq 'Approved' -and $Apply) { Add-ADGroupMember $q.Group -Members $q.SamAccountName; Write-LabLog 'AccessRequest' $q.SamAccountName "$($q.RequestID) granted $($q.Group)" }
  [pscustomobject]@{ Request=$q.RequestID; User=$q.SamAccountName; Group=$q.Group; Approver=$q.Approver; Decision=$decision; Reason=$reason }
}
$results | Format-Table -AutoSize | Out-String -Width 200
$results | Export-Csv C:\Lab\reports\access-requests-decisions.csv -NoTypeInformation
"Approved: $(@($results | Where-Object Decision -eq 'Approved').Count) | Rejected: $(@($results | Where-Object Decision -eq 'Rejected').Count) | Total: $($results.Count)"
