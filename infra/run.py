"""Upload and run a PowerShell script on the lab domain controller over WinRM (NTLM).

Usage: python3 infra/run.py scripts/01-build-directory.ps1 [--domain] [-- extra args]
Reads host from .secrets/host and the admin password from .secrets/admin_pw (never printed).
All files in data/ and scripts/ are synced to C:\\Lab\\ first.
"""
import sys, pathlib, base64, winrm

root = pathlib.Path(__file__).resolve().parent.parent
host = (root / ".secrets/host").read_text().strip()
pw = (root / ".secrets/admin_pw").read_text().strip()
args = sys.argv[1:]
domain = "--domain" in args
no_upload = "--no-upload" in args
args = [a for a in args if a not in ("--domain", "--no-upload")]
extra = []
if "--" in args:
    i = args.index("--"); extra = args[i + 1:]; args = args[:i]
user = "CONTOSO\\Administrator" if domain else "Administrator"

s = winrm.Session(f"http://{host}:5985/wsman", auth=(user, pw), transport="ntlm",
                  server_cert_validation="ignore", operation_timeout_sec=280, read_timeout_sec=300)


def upload(local: pathlib.Path, remote: str):
    data = base64.b64encode(local.read_bytes()).decode()
    chunk = 2000
    s.run_ps(f"Remove-Item -Force -ErrorAction SilentlyContinue '{remote}.b64'")
    for k in range(0, len(data), chunk):
        part = data[k:k + chunk]
        r = s.run_ps(f"Add-Content -NoNewline -Path '{remote}.b64' -Value '{part}'")
        if r.status_code != 0:
            raise SystemExit("upload failed: " + r.std_err.decode(errors="replace")[:500])
    s.run_ps(f"[IO.File]::WriteAllBytes('{remote}',[Convert]::FromBase64String((Get-Content -Raw '{remote}.b64'))); Remove-Item '{remote}.b64'")


s.run_ps("New-Item -ItemType Directory -Force C:\\Lab\\data,C:\\Lab\\scripts,C:\\Lab\\logs,C:\\Lab\\reports | Out-Null")
for folder in (() if no_upload else ("data", "scripts")):
    for f in sorted((root / folder).glob("*")):
        if f.is_file():
            upload(f, f"C:\\Lab\\{folder}\\{f.name}")

script = pathlib.Path(args[0]).name
r = s.run_cmd("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", f"C:\\Lab\\scripts\\{script}"] + extra)
out = r.std_out.decode(errors="replace")
err = r.std_err.decode(errors="replace")
print(out)
if err.strip():
    print("--- STDERR ---\n" + err[:6000], file=sys.stderr)
sys.exit(r.status_code)
