import json,subprocess,sys,numpy as np
from PIL import Image,ImageFilter
name=sys.argv[1]; W,H=666,1440; fps=30
S=[json.loads(l) for l in open(f'build/ocr/{name}.jsonl')]
S=[s for s in S if s['boxes'] and not all('-' in b[4] and any(c.isalpha() for c in b[4]) for b in s['boxes'])]
def boxes_at(t):
    out=[]
    for s in S:
        if abs(s['t']-t)<=0.45:
            for b in s['boxes']:
                if any(c.isalpha() for c in b[4]): continue
                out.append(b)
    return out
src=subprocess.Popen(['ffmpeg','-v','error','-i',f'build/proxies/{name}.mp4','-f','rawvideo','-pix_fmt','rgb24','-'],stdout=subprocess.PIPE)
dst=subprocess.Popen(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','30','-i','-','-c:v','libx264','-crf','18','-preset','veryfast','-pix_fmt','yuv420p',f'build/proxies/{name}_blur.mp4'],stdin=subprocess.PIPE)
i=0; n=0
while True:
    b=src.stdout.read(W*H*3)
    if len(b)<W*H*3: break
    t=i/fps; bx=boxes_at(t)
    if bx:
        im=Image.frombytes('RGB',(W,H),b)
        for x,y,w,h,_ in bx:
            x0=int((x-0.03)*W); y0=int((y-h*0.6)*H); x1=int((x+w+0.03)*W); y1=int((y+h*1.6)*H)
            x0,y0=max(0,x0),max(0,y0); x1,y1=min(W,x1),min(H,y1)
            reg=im.crop((x0,y0,x1,y1)).filter(ImageFilter.GaussianBlur(14))
            im.paste(reg,(x0,y0))
        b=im.tobytes(); n+=1
    dst.stdin.write(b); i+=1
dst.stdin.close(); dst.wait(); print(name,'frames',i,'blurred',n)
