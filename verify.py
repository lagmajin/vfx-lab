"""Compare browser-generated preset geometry with native C++17 output."""
from pathlib import Path
from shutil import which
from subprocess import run, check_output
from tempfile import TemporaryDirectory
from playwright.sync_api import sync_playwright
import struct, base64

with TemporaryDirectory() as tmp, sync_playwright() as pw:
    browser = pw.chromium.launch(executable_path=which('chromium'))
    page = browser.new_page()
    page.set_content(Path('index.html').read_text())
    page.evaluate('pause()')
    for i,seconds in [(0,0),(0,.41),(1,.24),(2,.67),(3,.41),(4,.56),(5,.84),(6,1.2),(0,6)]:
        page.evaluate("(i)=>choose(i)",i)
        page.evaluate('(s)=>{t=s;draw()}', seconds)
        with page.expect_download() as download:
            page.click('#cpp')
        download.value.save_as(Path(tmp) / 'arc_preset.hpp')
        geometry = page.evaluate('''() => {
            const n = wasm.frame(t,...pts.flat(),params.power,params.jitter,params.count,+seed.value,params.burst,...extra());
            return Array.from(new Float32Array(wasm.memory.buffer, wasm.data(), n*8));
        }''')
        if i==5:
            with page.expect_download() as png:
                page.click('#png')
            png.value.save_as(Path(tmp) / 'frame.png')
            data=base64.b64encode((Path(tmp) / 'frame.png').read_bytes()).decode()
            assert page.evaluate("""async data=>{
                const im=new Image();
                im.src='data:image/png;base64,'+data;
                await im.decode();
                const cv=document.createElement('canvas');
                cv.width=im.width;cv.height=im.height;
                const ctx=cv.getContext('2d');
                ctx.drawImage(im,0,0);
                const a=ctx.getImageData(0,0,cv.width,cv.height).data;
                return cv.width===1200 && cv.height===675 &&
                    a.some((v,i)=>i%4===3&&v===0) && a.some((v,i)=>i%4===3&&v>200);
            }""",data)
        with page.expect_download() as saved:
            page.click('#save')
        saved.value.save_as(Path(tmp) / 'config.json')
        before = page.evaluate('scene()')
        page.evaluate("i=>choose((i+1)%4)",i)
        page.set_input_files('#file',Path(tmp) / 'config.json')
        page.wait_for_function("s=>t===s",arg=seconds,timeout=3000)
        assert page.evaluate('scene()')==before
        if seconds > 0 and seconds < 6:
            demo = Path(tmp) / "native"
            run(["g++","-std=c++17","-O2","-ffp-contract=off","-DARC_PRESET","-I.","-I"+tmp,"native.cpp","-o",demo],check=True)
            if i==5:
                wasm_pixels=page.evaluate("""()=>{
                    const a=hdrPixels();let binary='';
                    for(let i=0;i<a.length;i+=8192)binary+=String.fromCharCode(...a.subarray(i,i+8192));
                    return btoa(binary)
                }""")
                native=check_output([demo,str(seconds),'--rgba'])
                assert native==base64.b64decode(wasm_pixels)
                print(len(native),'RGBA bytes matched')
            ppm = check_output([demo])
            assert ppm.startswith(b"P6\n1200 675\n255\n") and len(ppm)==1200*675*3+16
        exe = Path(tmp) / 'sample'
        run(['g++','-std=c++17','-ffp-contract=off','-I.', '-I'+tmp,'-x','c++','-','-o',exe],
            input=b"""
#include <cstdio>
#include <arc_preset.hpp>
int main() {
    arc::sample(arc_preset::seconds, arc_preset::params, [](arc::Stroke s){
        static_assert(sizeof(s)==8*sizeof(float));
        std::fwrite(&s,sizeof(s),1,stdout);
    });
}
""", check=True)
        assert check_output([exe]) == struct.pack(f'{len(geometry)}f', *geometry)
        print(seconds, len(geometry)//8, 'strokes matched')
    browser.close()
