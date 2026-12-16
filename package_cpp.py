"""Build a standalone C++17 integration kit using the actual browser exports."""
import json
from pathlib import Path
from shutil import which
from zipfile import ZipFile, ZIP_DEFLATED

from playwright.sync_api import sync_playwright

names = ['bonfire', 'blue', 'burst', 'smoke', 'river', 'discharge']
sources = ['scene.hpp', 'plume.hpp', 'projection.hpp', 'hdr.hpp', 'arc.hpp',
           'composite.cpp', 'INTEGRATION.md', 'player_test.cpp']

with sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=which('chromium'))
    page = browser.new_page()
    page.set_content(Path('index.html').read_text())
    page.evaluate('pause();window.requestAnimationFrame=()=>{}')
    files = {}
    for index, name in enumerate(names):
        folder = 'arc-kit/presets/'+name+'/'
        page.evaluate('i=>buildScene(i)', index)
        with page.expect_download() as saved:
            page.click('#save')
        data = saved.value.path().read_bytes()
        files[folder+'scene.json'] = data
        page.evaluate('i=>buildScene(i)', (index+1) % len(names))
        page.evaluate("""async text=>{
            const transfer=new DataTransfer();
            transfer.items.add(new File([text],"scene.json"));
            file.files=transfer.files;
            await file.onchange();
        }""", data.decode())
        assert page.evaluate("scene()") == json.loads(data), name
        with page.expect_download() as header:
            page.click('#cpp')
        files[folder+'arc_preset.hpp'] = header.value.path().read_bytes()
        print(name, 'round trip passed', flush=True)
    browser.close()

with ZipFile('arc-cpp.zip', 'w', compression=ZIP_DEFLATED) as archive:
    for src in sources:
        archive.write(src, 'arc-kit/'+src)
    for path, data in files.items():
        archive.writestr(path, data)
