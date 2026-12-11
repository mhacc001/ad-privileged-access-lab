# Active Directory & Privileged Access Lab

A Windows Server 2022 domain controller (`contoso.lab`) built on AWS. On it I ran the day-to-day work of an IAM analyst: joiner/mover/leaver provisioning, access requests under approval rules, orphaned-account cleanup, and a privileged access review with remediation. Everything is PowerShell against real Active Directory, driven from HR data, and every change is logged.

The starting directory is deliberately "inherited": terminated employees still enabled, orphaned accounts, daily-use accounts in Domain Admins, a service account with an SPN in Domain Admins, and a disabled former admin still in Administrators. The lab measures that state, fixes it, and measures it again.

## Results

| Check | Before | After |
|---|---|---|
| Accounts in privileged groups (excluding the built-in break-glass Administrator) | 6 | 1 (`adm-ehayes`, the Tier 0 admin account) |
| Privileged accounts with a finding | 5 | 0 |
| Accounts flagged by the hygiene review | 8 of 42 (19%) | 2 of 42 (4.8%) |
| Terminated in HR but still enabled | 3 | 0 |
| Enabled orphaned accounts (in AD, not in HR) | 2 | 0 |
| Disabled accounts still in groups | 1 | 0 |
| Helpdesk delegation tests (run as the helpdesk user) | n/a | 5 of 5 passed |

Other numbers:
- **29** joiners were provisioned from the HR roster, each into role-based groups.
- **2** movers and **3** leavers were processed. For leavers, 13 group memberships were snapshotted and then removed.
- **8** access requests were evaluated: 4 approved, 4 rejected (self-approval, wrong approver, a Domain Admins request, and a separation-of-duties conflict).
- **45** IAM actions were written to an audit log ([reports/iam-actions.csv](reports/iam-actions.csv)).

The 2 findings left after cleanup are the service accounts `svc-backup` and `svc-sql`. Their passwords never rotate. The fix is to move them to group Managed Service Accounts (gMSA). I documented that as residual risk instead of marking it closed.

## What each script does

| Script | Work |
|---|---|
| `00-promote-dc.ps1` | Promotes the server to the first domain controller of a new forest, `contoso.lab`. |
| `01-build-directory.ps1` | Builds the OU structure (per-department user OUs, role and resource group OUs, tiered admin OUs, service accounts, disabled users) and the group model: 7 global role groups (`GG_`) nested into 10 domain-local resource groups (`DL_`). Also sets up tier admin groups and a helpdesk group. Sets the domain password and lockout policy (12 characters, 180 days, lockout after 5 attempts), a stricter fine-grained policy for admin tiers (16 characters, 90 days, lockout after 3), and a screen-lock GPO. |
| `02-seed-legacy-state.ps1` | Plants the inherited problems listed above. |
| `03-jml.ps1 -Mode Joiner\|Mover\|Leaver` | Reads `data/hr_roster.csv` and `data/role_map.json`. **Joiner:** creates the account in the right OU, sets the manager, assigns role groups. **Mover:** works out which groups to remove and add, then moves the OU. **Leaver:** snapshots access, disables the account, resets the password, removes all groups, moves it to Disabled-Users. Dry-run by default; `-Apply` makes the changes. |
| `04-access-requests.ps1` | Processes the access request queue. A request is granted only if the approver is the requester's manager in HR. It is rejected for self-approval, for privileged groups, and for a separation-of-duties conflict (AP vendor create plus AP payment approve). Requests for access the user already has are skipped. |
| `05-privileged-access-review.ps1` | Recursively expands Domain/Enterprise/Schema Admins, Administrators and the legacy operator groups. Flags daily-use accounts with admin rights, disabled-but-privileged accounts, service accounts with SPNs (Kerberoastable), non-expiring passwords, and leftover `adminCount=1` objects. |
| `06-remediate-privileged.ps1` | Removes daily accounts from Domain Admins, since each admin keeps a separate `adm-` account. Removes the service account from DA, the disabled ex-admin from Administrators, and the helpdesk user from Account Operators. In its place, delegates only Reset Password + Unlock on the Users OU to `Helpdesk-Password-Reset`. Clears `adminCount` and restores ACL inheritance on de-privileged accounts. Snapshots and disables orphaned accounts. |
| `07-hygiene-report.ps1` | Compares AD with HR: orphaned, terminated-but-enabled, disabled-with-groups, missing manager, non-rotating passwords. |
| `08-verify-delegation.ps1` | Logs in as the helpdesk user and proves least privilege: can reset and unlock a normal user, cannot add itself to Domain Admins, reset a Tier 0 admin, or disable accounts. |

## Screenshots

Each image is rendered from the real console output of the run (captured over WinRM in [output/](output/)).

**Inherited state: privileged access review before**
![Privileged access review before](screenshots/06-privileged-review-before.png)

**Account hygiene before**
![Hygiene before](screenshots/07-hygiene-before.png)

**Joiner provisioning from HR data**
![Joiner](screenshots/03-joiner-apply.png)

**Access requests under approval rules**
![Access requests](screenshots/04-access-requests.png)

**Movers and leavers**
![Mover and leaver](screenshots/05-mover-leaver.png)

**Remediation**
![Remediation](screenshots/08-remediate-apply.png)

**Privileged access review after**
![Privileged access review after](screenshots/09-privileged-review-after.png)

**Account hygiene after**
![Hygiene after](screenshots/10-hygiene-after.png)

**Delegation test as the helpdesk user**
![Delegation test](screenshots/11-verify-delegation.png)

More: [directory build](screenshots/01-build-directory.png), [seeded legacy state](screenshots/02-seed-legacy-state.png).

## Reports

All in [reports/](reports/): before/after privileged access reviews, before/after account hygiene, access request decisions, leaver and orphan access snapshots (kept so access can be restored or audited), the delegation test, and the IAM action log.

## Run it yourself

```bash
pip install pywinrm
infra/launch.sh                       # EC2 t3.medium, WinRM/RDP open to your IP only
python3 infra/run.py scripts/00-promote-dc.ps1 -- -DsrmPassword '<pw>'
python3 infra/run.py scripts/01-build-directory.ps1 --domain
python3 infra/run.py scripts/02-seed-legacy-state.ps1 --domain --no-upload
python3 infra/run.py scripts/03-jml.ps1 --domain --no-upload -- -Mode Joiner -Apply
python3 infra/run.py scripts/07-hygiene-report.ps1 --domain --no-upload -- -Label before
python3 infra/run.py scripts/05-privileged-access-review.ps1 --domain --no-upload -- -Label before
python3 infra/run.py scripts/04-access-requests.ps1 --domain --no-upload -- -Apply
python3 infra/run.py scripts/03-jml.ps1 --domain --no-upload -- -Mode Mover -Apply
python3 infra/run.py scripts/03-jml.ps1 --domain --no-upload -- -Mode Leaver -Apply
python3 infra/run.py scripts/06-remediate-privileged.ps1 --domain --no-upload -- -Apply
python3 infra/run.py scripts/05-privileged-access-review.ps1 --domain --no-upload -- -Label after
python3 infra/run.py scripts/07-hygiene-report.ps1 --domain --no-upload -- -Label after
python3 infra/run.py scripts/08-verify-delegation.ps1 --domain --no-upload
infra/teardown.sh                     # terminate the instance, delete the security group
```

Every change script dry-runs first and only changes AD with `-Apply`. Passwords are generated on the box and never written to output. All names and data are fictional.
