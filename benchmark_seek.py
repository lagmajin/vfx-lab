"""Run against a local single-file build. Use the same six-field fire preset."""
from pathlib import Path
from shutil import which
from statistics import median
from sys import argv
from playwright.sync_api import sync_playwright

with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=which("chromium"))
    for filename in argv[1:] or ["index.html"]:
        page = browser.new_page()
        page.set_content(Path(filename).read_text())
        page.evaluate("pause()")
        page.set_input_files("#file", "fire.json")
        page.wait_for_function("t===1.2 && scene().layers[0].gain===.45")
        times = page.evaluate("""()=>{
            const times=[];
            for(let i=0;i<=11;i++){
                t=(60-i)/10;
                const begin=performance.now();
                draw();
                times.push(Math.round(performance.now()-begin));
            }
            return times;
        }""")
        print(filename,"ms:",times,"median rewind:",median(times[1:]),flush=True)
        page.close()
    browser.close()
