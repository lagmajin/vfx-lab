import base64,csv,subprocess
from PIL import Image,ImageDraw,ImageFont
import numpy as np
font=lambda size:ImageFont.truetype('C:/Windows/Fonts/meiryo.ttc',size)
title,normal,small=font(30),font(22),font(18)
cold=np.array([10,34,68])
raw=list(csv.DictReader(open('thermal.csv')))
ref=list(csv.DictReader(open('control.csv')))
assert len(raw)==len(ref)==120
with subprocess.Popen(['ffmpeg','-v','error','-n','-f','rawvideo','-pix_fmt','rgb24','-s','1280x720','-r','30','-i','-','-pix_fmt','yuv420p','-c:v','libx264','-crf','15','-movflags','+faststart','thermal.mp4'],stdin=subprocess.PIPE) as proc,open('fields.js') as f:
    next(f)
    for i,(a,b) in enumerate(zip(raw,ref)):
        src=np.frombuffer(base64.b64decode(next(f).split("'")[1]),dtype=np.uint8).reshape(320,480,4)[::-1]/255.
        im=Image.new('RGB',(1280,720),'#040e20')
        g=ImageDraw.Draw(im)
        for k,(label,end,legend) in enumerate([('固相率',[209,246,255],'濃紺  0%     →     白  100%'),('相対温度',[255,170,84],'濃紺  −0.64     →     橙  0（凝固点）')]):
            x=32+620*k
            g.text((x,28),label,font=title,fill='white')
            pix=cold+(end-cold)*src[:,:,k:k+1]
            im.paste(Image.fromarray(pix.astype('uint8')).resize((596,342)),(x,90))
            g.text((x,446),legend,font=small,fill='#b3cde1')
        for k,(label,row,c) in enumerate([('潜熱あり',a,'#83e7ff'),('潜熱なし',b,'#fcb57b')]):
            y=520+66*k
            g.text((32,y),label,font=normal,fill=c)
            val=float(row['solid'])
            g.rectangle((184,y+6,1024,y+23),fill='#162b43')
            g.rectangle((184,y+6,184+840*val,y+23),fill=c)
            g.text((1050,y),f'{100*val:5.1f} %',font=normal,fill=c)
        g.text((32,663),f'画面全体の固相率     /     {i+1:03d}  of  120',font=small,fill='#8da4c3')
        proc.stdin.write(im.tobytes())
    proc.stdin.close()
assert proc.returncode==0
assert int(subprocess.check_output(['ffprobe','-v','error','-count_frames','-show_entries','stream=nb_read_frames','-of','csv=p=0','thermal.mp4']))==120
