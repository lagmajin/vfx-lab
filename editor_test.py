"""Browser workflow, archive integrity and multi-frame C++ parity."""
import base64
import json
from pathlib import Path
from shutil import which
from subprocess import run, check_output
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from playwright.sync_api import sync_playwright

with TemporaryDirectory() as folder, sync_playwright() as pw:
    root = Path(folder)
    browser = pw.chromium.launch(executable_path=which('chromium'))
    page = browser.new_page(viewport={"width": 1440, "height": 960})
    page.set_default_timeout(10000)
    errors=[]
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.set_content(Path('index.html').read_text())
    page.evaluate('pause()')
    page.click('#layerB')
    page.select_option('#recipe',index=1)
    page.click('#layerA')
    page.click('#gasTab')
    assert page.evaluate("active===0 && !gasPanel.hidden")
    page.click('#layerA')
    old = page.evaluate('scene()')
    page.click('#randomize')
    changed = page.evaluate('scene()')
    assert old!=changed
    page.click('#undo')
    assert old==page.evaluate('scene()')
    page.click('#redo')
    assert changed==page.evaluate('scene()')
    for i in [1,2,3,4,0]:
        page.select_option('#scenePick',index=i)
        print('scene',i,page.evaluate('scene().gas'))
    page.set_input_files('#file','fire.json')
    page.wait_for_function('gasValues()[6]===0')
    assert page.evaluate('gasValues().slice(0,6)')==json.loads(Path('fire.json').read_text())['gas']
    page.evaluate('buildScene(1)')
    page.click('#sequence')
    page.fill('#inTime','0.5')
    page.fill('#outTime','0.4')
    assert page.is_disabled('#startExport')
    page.fill('#outTime','0.7')
    page.select_option('#fps','30')
    t=page.evaluate('t')
    with page.expect_download() as download:
        page.click('#startExport')
    download.value.save_as(root/'frames.zip')
    with ZipFile(root/'frames.zip') as z:
        assert z.testzip() is None and len(z.namelist())==7
        assert json.loads(z.read('scene.json'))['range']['count']==6
        for n in range(6):
            img=z.read(f'frame_{n:04d}.png')
            assert img[:8]==b'\x89PNG\r\n\x1a\n' and img[25]==6
        assert z.read('frame_0000.png')!=z.read('frame_0005.png')
    assert page.evaluate('t')==t
    page.click('#sequence')
    page.fill('#outTime','6')
    page.click('#startExport')
    page.click('#cancelExport')
    page.wait_for_function('!exporting')
    assert page.evaluate('t')==t
    page.click('#cancelExport')
    # A full-size atlas fits 3 columns x 6 rows. The next frame starts page two.
    page.evaluate("buildScene(5)")
    page.click('#sequence')
    page.select_option('#format','1200')
    page.fill('#inTime','0')
    page.fill('#outTime','0.63')
    with page.expect_download() as download:
        page.click('#startExport')
    download.value.save_as(root/'atlas.zip')
    with ZipFile(root/'atlas.zip') as z:
        assert z.testzip() is None
        atlas=json.loads(z.read('atlas.json'))
        assert len(atlas['pages'])==2 and len(atlas['frames'])==19
        for item in atlas['frames']:
            sheet=atlas['pages'][item['page']]
            assert item['x']+item['width']+2<=sheet['width']<=4096
            assert item['y']+item['height']+2<=sheet['height']<=4096
        assert atlas['frames'][18]['page']==1
    with page.expect_download() as download:
        page.evaluate('()=>{buildScene(3);const a=gasValues();a[14]=16;setGas(a)}')
        page.click('#cpp')
    download.value.save_as(root/'arc_preset.hpp')
    binary=root/'render'
    run(['g++','-std=c++17','-ffp-contract=off','-O2','-DARC_PRESET','-I.','-I'+folder,
         'native.cpp','-o',binary],check=True)
    raw=check_output([binary,'.5','--rgba','6','30'])
    size=1200*675*4
    assert len(raw)==6*size
    for n in [5,0,3]:
        js=page.evaluate("""n=>{
            t=.5+n/30;
            const a=hdrPixels();let binary='';
            for(let i=0;i<a.length;i+=8192)binary+=String.fromCharCode(...a.subarray(i,i+8192));
            return btoa(binary)
        }""",n)
        assert raw[n*size:(n+1)*size]==base64.b64decode(js)
    for args in [['5.9','--rgba','8','30'],['nan'],['0','--rgba','2','0']]:
        assert run([binary]+args,capture_output=True).returncode==2
    for w in [390,768,1100,1440]:
        page.set_viewport_size({'width':w,'height':900})
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth'),w
    assert not errors,errors
    print('Editor tests passed')
    browser.close()
