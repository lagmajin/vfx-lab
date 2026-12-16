"""Compare browser-generated preset geometry with native C++17 output."""
from pathlib import Path
from shutil import which
from subprocess import run, check_output
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright
import struct

with TemporaryDirectory() as tmp, sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=which('chromium'))
    page = browser.new_page()
    page.set_content(Path('index.html').read_text())
    page.evaluate('pause()')
    for seconds in (0, 0.41, 6):
        page.evaluate('(s)=>{t=s;draw()}', seconds)
        with page.expect_download() as download:
            page.click('#cpp')
        download.value.save_as(Path(tmp) / 'arc_preset.hpp')
        geometry = page.evaluate('''() => {
            const n = wasm.frame(t,...pts.flat(),params.power,params.jitter,params.count,+seed.value,params.burst);
            return Array.from(new Float32Array(wasm.memory.buffer, wasm.data(), n*7));
        }''')
        if seconds == 0.41:
            demo = Path(tmp) / "native"
            run(["g++","-std=c++17","-DARC_PRESET","-I.","-I"+tmp,"native.cpp","-o",demo],check=True)
            ppm = check_output([demo])
            assert ppm.startswith(b"P6\n1200 675\n255\n") and len(ppm)==1200*675*3+16
        exe = Path(tmp) / 'sample'
        run(['g++','-std=c++17','-ffp-contract=off','-I.', '-I'+tmp,'-x','c++','-','-o',exe],
            input=b"""
#include <cstdio>
#include <arc_preset.hpp>
int main() {
    arc::sample(arc_preset::seconds, arc_preset::params, [](arc::Stroke s){
        static_assert(sizeof(s)==7*sizeof(float));
        std::fwrite(&s,sizeof(s),1,stdout);
    });
}
""", check=True)
        assert check_output([exe]) == struct.pack(f'{len(geometry)}f', *geometry)
        print(seconds, len(geometry)//7, 'strokes matched')
    browser.close()
