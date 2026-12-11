Import-Module ActiveDirectory
$Script:Domain = Get-ADDomain
$Script:DN = $Domain.DistinguishedName
$Script:UsersOU = "OU=Users,OU=Contoso,$DN"
$Script:DisabledOU = "OU=Disabled-Users,OU=Contoso,$DN"
$Script:Roster = Import-Csv C:\Lab\data\hr_roster.csv
$Script:RoleMap = Get-Content -Raw C:\Lab\data\role_map.json | ConvertFrom-Json
function New-LabPassword { $c = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#%'; -join (1..20 | ForEach-Object { $c | Get-Random }) + 'a1!' }
function Get-RoleGroups($dept, $title) {
  $g = @($RoleMap._baseline) + @($RoleMap.$dept)
  if ($RoleMap.title_extras.$title) { $g += @($RoleMap.title_extras.$title) }
  $g | Select-Object -Unique }
function Write-LabLog($action, $user, $detail) {
  [pscustomobject]@{ Timestamp = (Get-Date).ToString('s'); Action = $action; User = $user; Detail = $detail } |
    Export-Csv C:\Lab\logs\iam-actions.csv -Append -NoTypeInformation }
