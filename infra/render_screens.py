"""Render captured WinRM console output (output/*.txt) as terminal-style PNGs for the README."""
import pathlib
from PIL import Image, ImageDraw, ImageFont
root = pathlib.Path(__file__).resolve().parent.parent
font = ImageFont.truetype("/System/Library/Fonts/Menlo.ttc", 15)
shots = [  # (png name, command shown, output files)
 ("01-build-directory", r"PS C:\Lab> .\scripts\01-build-directory.ps1", ["01-build-directory.txt"]),
 ("02-seed-legacy-state", r"PS C:\Lab> .\scripts\02-seed-legacy-state.ps1", ["02-seed-legacy-state.txt"]),
 ("03-joiner-apply", r"PS C:\Lab> .\scripts\03-jml.ps1 -Mode Joiner -Apply", ["03b-joiner-apply.txt"]),
 ("04-access-requests", r"PS C:\Lab> .\scripts\04-access-requests.ps1 -Apply", ["04-access-requests.txt"]),
 ("05-mover-leaver", r"PS C:\Lab> .\scripts\03-jml.ps1 -Mode Mover -Apply; .\scripts\03-jml.ps1 -Mode Leaver -Apply", ["03-Mover-apply.txt", "03-Leaver-apply.txt"]),
 ("06-privileged-review-before", r"PS C:\Lab> .\scripts\05-privileged-access-review.ps1 -Label before", ["05a-priv-review-before.txt"]),
 ("07-hygiene-before", r"PS C:\Lab> .\scripts\07-hygiene-report.ps1 -Label before", ["07a-hygiene-before.txt"]),
 ("08-remediate-apply", r"PS C:\Lab> .\scripts\06-remediate-privileged.ps1 -Apply", ["06b-remediate-apply.txt"]),
 ("09-privileged-review-after", r"PS C:\Lab> .\scripts\05-privileged-access-review.ps1 -Label after", ["05b-priv-review-after.txt"]),
 ("10-hygiene-after", r"PS C:\Lab> .\scripts\07-hygiene-report.ps1 -Label after", ["07b-hygiene-after.txt"]),
 ("11-verify-delegation", r"PS C:\Lab> .\scripts\08-verify-delegation.ps1", ["08-verify-delegation.txt"]),
]
BG, FG, PROMPT, TITLE = (1, 36, 86), (238, 237, 240), (249, 241, 165), (40, 40, 40)
out = root / "screenshots"; out.mkdir(exist_ok=True)
for name, cmd, files in shots:
    lines = [cmd]
    for f in files:
        body = (root / "output" / f).read_text().rstrip().splitlines()
        while body and not body[0].strip(): body.pop(0)
        lines += body + [""]
    lines = [l.rstrip() for l in lines]
    # collapse runs of blank lines
    clean = []
    for l in lines:
        if l == "" and clean and clean[-1] == "": continue
        clean.append(l)
    lines = clean + [r"PS C:\Lab> "]
    lh, cw = 20, font.getlength("M")
    w = int(max(70, max(len(l) for l in lines)) * cw) + 40
    h = len(lines) * lh + 30 + 34
    img = Image.new("RGB", (w, h), BG); d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, 30], fill=TITLE)
    d.text((12, 7), "WinRM session (CONTOSO\\Administrator)  -  DC01.contoso.lab", font=font, fill=(220, 220, 220))
    for i, l in enumerate(lines):
        col = PROMPT if l.startswith("PS C:") else FG
        d.text((16, 44 + i * lh), l, font=font, fill=col)
    img.save(out / f"{name}.png"); print(name, img.size)
