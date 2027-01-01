"""Render the D track with the same Canvas player as the live preview."""
from pathlib import Path
from playwright.sync_api import sync_playwright
import base64
import subprocess
import sys

root = Path(__file__).resolve().parent
target = root / (sys.argv[1] if len(sys.argv)>1 else "iceoptics.mp4")
if target.exists():
    raise FileExistsError(target)
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="msedge")
    page = browser.new_page()
    page.on("pageerror",lambda e: print(str(e)[:160]))
    page.on("console",lambda e: print(e.text[:300]) if e.type=="error" else None)
    page.goto((root/"index.html").as_uri()+("?capture&tir" if "--tir" in sys.argv else "?capture"))
    page.wait_for_function("typeof layers!=='undefined' && typeof pieces!=='undefined' && typeof fields!=='undefined' && typeof draw==='function'")
    count=72 if "--tir" in sys.argv else 225
    if "--tir" in sys.argv: page.evaluate("frameIndex=112;draw()")
    command = ["ffmpeg","-v","error","-n","-f","image2pipe","-framerate","30",
               "-i","-","-c:v","libx264","-crf","15","-pix_fmt","yuv420p",
               "-movflags","+faststart",str(target)]
    with subprocess.Popen(command,stdin=subprocess.PIPE) as enc:
        for i in range(count):
            png = base64.b64decode(page.evaluate("canvas.toDataURL().split(',')[1]"))
            if i == 146 and len(sys.argv)==1:
                (root/"preview.png").write_bytes(png)
            enc.stdin.write(png)
            page.evaluate("step();draw()")
        enc.stdin.close()
    browser.close()
    if enc.returncode:
        raise SystemExit(enc.returncode)
    actual = subprocess.check_output(["ffprobe","-v","error","-count_frames",
        "-select_streams","v:0","-show_entries","stream=nb_read_frames",
        "-of","csv=p=0",str(target)])
    assert int(actual)==count
