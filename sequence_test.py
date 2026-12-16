"""Compare all six built-in scenes with their exported C++ presets at 30 Hz."""
from pathlib import Path
from shutil import which
from subprocess import PIPE, Popen, run
from tempfile import TemporaryDirectory
from zlib import crc32

from playwright.sync_api import sync_playwright

with TemporaryDirectory() as folder, sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=which('chromium'))
    page = browser.new_page()
    page.set_content(Path('index.html').read_text())
    page.evaluate('pause();window.requestAnimationFrame=()=>{};running=true')
    binary = Path(folder)/'render'
    for i in range(6):
        page.evaluate('i=>buildScene(i)', i)
        with page.expect_download() as download:
            page.click('#cpp')
        download.value.save_as(Path(folder)/'arc_preset.hpp')
        run(['g++', '-std=c++17', '-O3', '-ffp-contract=off', '-DARC_PRESET',
             '-I.', '-I'+folder, 'native.cpp', '-o', binary], check=True)
        with Popen([binary, '0', '--rgba', '180', '30'], stdout=PIPE) as child:
            for n in range(180):
                rgba = child.stdout.read(1200*675*4)
                assert len(rgba) == 1200*675*4
                web = page.evaluate('n=>{t=n/30;return crc(hdrPixels())}', n)
                assert crc32(rgba) == web, (i, n, crc32(rgba), web)
            assert child.wait() == 0
        print('scene', i, '180 RGBA checksums match', flush=True)
    browser.close()
