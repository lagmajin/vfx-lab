import csv,json,subprocess
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
def records(name):
    with open(name+'.csv') as f:return list(csv.DictReader(f))
for name in ('control','noTip','stress'):
    r=records(name)
    assert len(r)==225
    print(name,r[-1]['broken'],sum(int(x['adjacent']) for x in r))
assert int(records('control')[-1]['broken'])==0
lines=Path('stress.js').read_text().splitlines()
title=ImageFont.truetype('C:/Windows/Fonts/meiryo.ttc',26)
small=ImageFont.truetype('C:/Windows/Fonts/meiryo.ttc',18)
pal=np.array([[4,14,34],[16,62,113],[25,170,192],[253,166,42],[247,44,28]])
colors=np.array([np.interp(np.arange(256),np.linspace(0,255,len(pal)),col) for col in pal.T]).T.astype('uint8')
with subprocess.Popen(['ffmpeg','-v','error','-n','-f','rawvideo','-pix_fmt','rgb24','-s','1280x720','-r','30','-i','-','-pix_fmt','yuv420p','-c:v','libx264','-crf','15','-movflags','+faststart','stress.mp4'],stdin=subprocess.PIPE) as proc:
    for i,row in enumerate(r):
        stress,edges=json.loads('['+lines[i+1].rstrip(',').replace(',]',']')+']')
        assert len(edges)==6*int(row['broken'])
        heat=np.asarray(Image.fromarray(np.array(stress,dtype=np.uint8).reshape(46,80)[::-1]).resize((1040,598),Image.Resampling.BILINEAR))
        im=Image.new('RGB',(1280,720),'#030b19')
        im.paste(Image.fromarray(colors[heat]),(24,78))
        g=ImageDraw.Draw(im)
        for x,y,u,v,w,t in np.array(edges).reshape(-1,6):
            g.line((24+x*13,676-y*13,24+u*13,676-v*13),'white' if i-t<4 else '#091122',max(2,int(w*8)))
        g.text((24,18),'氷表面の引張応力  /  相対値',font=title,fill='white')
        g.text((824,24),f'{i/30:4.2f} s     破断 {len(edges)//6:,} 本',font=small,fill='white')
        for j in range(256):g.line((1098,355-j,1120,355-j),tuple(colors[j]))
        for j,t in enumerate(['高い','低い']):g.text((1134,90+j*245),t,font=small,fill='white')
        g.text((1098,428),'白  新しい亀裂',font=small,fill='white')
        g.text((1098,470),'紺  既存の亀裂',font=small,fill='#98b6d1')
        proc.stdin.write(im.tobytes())
    proc.stdin.close()
assert proc.returncode==0
for path in ('stress.mp4','icefracture.mp4'):
    info=subprocess.check_output(['ffprobe','-v','error','-count_frames','-show_entries','stream=width,height,nb_read_frames,r_frame_rate','-of','csv=p=0',path]).strip()
    print(path,info)
    assert info==b'1280,720,30/1,225'
