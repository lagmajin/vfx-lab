"""Render the D track with the same Canvas player as the live preview."""
from pathlib import Path
from playwright.sync_api import sync_playwright
import base64
import subprocess
import sys

root = Path(__file__).resolve().parent
target = root / (sys.argv[1] if len(sys.argv)>1 else "rollup.mp4")
if target.exists():
    raise FileExistsError(target)
with sync_playwright() as pw:
    browser = pw.chromium.launch(channel="msedge")
    page = browser.new_page()
    slow = "--slow" in sys.argv
    page.set_default_timeout(90000)
    page.goto((root/"index.html").as_uri()+"?capture"+("&slow" if slow else ""))
    page.on("pageerror",lambda err: print(err))
    if "--mesh" in sys.argv: page.click("#mesh")
    if "--heat" in sys.argv: page.click("#heat")
    if "--matched" in sys.argv: page.evaluate("params.matched.value=1;draw()")
    if "--direct" in sys.argv: page.click("#bounce")
    if "--return" in sys.argv: page.evaluate("params.heatMap.value=2;draw()")
    if "--band" in sys.argv: page.evaluate("(n)=>{params.heatMap.value=n;draw()}",int(sys.argv[-1]))
    assert page.locator("canvas").count()==1, "Run ../advected/solve.py and billow.d before exporting"
    count = page.evaluate("timeline.length")
    assert count == (90 if slow else 108)
    command = ["ffmpeg","-v","error","-n","-f","image2pipe","-framerate","30",
               "-i","-","-c:v","libx264","-crf","15","-pix_fmt","yuv420p",
               "-movflags","+faststart",str(target)]
    with subprocess.Popen(command,stdin=subprocess.PIPE) as enc:
        for i in range(count):
            png = base64.b64decode(page.evaluate("canvas.toDataURL().split(',')[1]"))
            if i == 14 and not slow and len(sys.argv)==1:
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
