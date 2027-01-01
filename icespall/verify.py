import csv,json,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont

def rows(name):
    with open(name+'.csv') as f:return list(csv.DictReader(f))
depth=rows('depth')
parts=rows('energy')
assert len(depth)==225 and all(int(a['started'])==0 for a in rows('control'))
released=float(depth[-1]['energy'])
allocated=sum(float(p['elastic']) for p in parts)
kinetic=sum(float(p['translation'])+float(p['rotation']) for p in parts)
assert allocated<=released and kinetic<=.38*allocated
assert sum(int(p['cells']) for p in parts)==3680
tracks=[x for x in Path('pieces.js').read_text().splitlines() if 'track:[' in x]
assert len(tracks)==len(parts)
for p,line in zip(parts,tracks):
    track=json.loads('['+line.split('track:[')[1].split(']')[0].rstrip(',')+']')
    t=int(p['detach'])
    assert len(track)==285*4 and track[:4*(t+1)]==track[:4]*(t+1)
    assert float(p['translation'])+float(p['rotation'])<=.38*float(p['elastic'])+2e-10
print('released, allocated, launch',released,allocated,kinetic)
print('pieces, first and last separation',len(parts),min(int(p['detach']) for p in parts),max(int(p['detach']) for p in parts))
events=json.loads(Path('events.js').read_text().split('=',1)[1].rstrip(';'))
font=lambda n:ImageFont.truetype('C:/Windows/Fonts/meiryo.ttc',n)
title,middle,small=font(28),font(22),font(17)
colors=['#4779b2','#428fe3','#4ac8ed','#96f8e4','#ffd369','#ff7846']
state={}
with subprocess.Popen(['ffmpeg','-v','error','-n','-f','rawvideo','-pix_fmt','rgb24','-s','1280x720','-r','30','-i','-','-pix_fmt','yuv420p','-c:v','libx264','-crf','15','-movflags','+faststart','penetration.mp4'],stdin=subprocess.PIPE) as proc:
    for i,row in enumerate(depth):
        for k,x,y,u,v,z in events[i]:
            assert state.get(k,(0,0,0,0,0))[4]+1==z
            state[k]=(x,y,u,v,z)
        assert len(state)==int(row['started']) and sum(e[-1]==6 for e in state.values())==int(row['through'])
        if i<60:continue
        im=Image.new('RGB',(1280,720),'#040e1c')
        g=ImageDraw.Draw(im)
        g.text((28,24),'厚み方向の亀裂進展',font=title,fill='white')
        g.text((790,28),f'本編   {i/30:.2f} s',font=middle,fill='#ccdeef')
        g.rectangle((28,93,988,645),fill='#0b213b')
        for x,y,u,v,z in state.values():
            g.line((28+x*12,645-y*12,28+u*12,645-v*12),colors[z-1],width=2 if z<6 else 3)
        for j,color in enumerate(colors):
            y=93+j*41
            g.rectangle((1024,y,1050,y+24),fill=color)
            g.text((1068,y),['表面','2 層','3 層','4 層','5 層','裏面まで貫通'][j],font=small,fill='white')
        for j,(label,val) in enumerate([('表面の破断',len(state)),('貫通した結合',int(row['through'])),('分離した氷片',sum(int(p['detach'])<=i for p in parts))]):
            y=369+j*100
            g.text((1024,y),label,font=small,fill='#93b4d1')
            g.text((1024,y+26),f'{val:,}',font=title,fill='white')
        g.text((28,670),'分離前の位置に重ねて表示  /  厚さ 18 cm を 6 層に分割',font=small,fill='#a8c5dd')
        proc.stdin.write(im.tobytes())
    proc.stdin.close()
assert proc.returncode==0
for path,n in [('penetration.mp4',165),('icespall.mp4',285)]:
    info=subprocess.check_output(['ffprobe','-v','error','-count_frames','-show_entries','stream=width,height,nb_read_frames,r_frame_rate','-of','csv=p=0',path]).strip()
    assert info.decode()==f'1280,720,30/1,{n}'
    print(path,info.decode())
