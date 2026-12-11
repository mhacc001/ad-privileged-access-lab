"""Upload specific files to C:\\Lab\\<folder>\\ on the DC. Usage: python3 infra/push.py scripts/x.ps1 data/y.csv"""
import sys, pathlib, base64, winrm
root = pathlib.Path(__file__).resolve().parent.parent
host = (root / ".secrets/host").read_text().strip(); pw = (root / ".secrets/admin_pw").read_text().strip()
s = winrm.Session(f"http://{host}:5985/wsman", auth=("CONTOSO\\Administrator", pw), transport="ntlm")
for a in sys.argv[1:]:
    f = (root / a).resolve(); remote = f"C:\\Lab\\{f.parent.name}\\{f.name}"
    data = base64.b64encode(f.read_bytes()).decode()
    s.run_ps(f"Remove-Item -Force -ErrorAction SilentlyContinue '{remote}.b64'")
    for k in range(0, len(data), 2000):
        s.run_ps(f"Add-Content -NoNewline -Path '{remote}.b64' -Value '{data[k:k+2000]}'")
    r = s.run_ps(f"[IO.File]::WriteAllBytes('{remote}',[Convert]::FromBase64String((Get-Content -Raw '{remote}.b64'))); Remove-Item '{remote}.b64'; (Get-Item '{remote}').Length")
    print(a, "->", r.std_out.decode().strip(), "bytes (local", f.stat().st_size, ")")
