import sys,glob
from PIL import Image,ImageDraw
d,a,b,out=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]
cols=int(sys.argv[5]) if len(sys.argv)>5 else 6
step=int(sys.argv[6]) if len(sys.argv)>6 else 1
fr=list(range(a,b+1,step))
ims=[Image.open(f"{d}/{i+1:04d}.jpg") for i in fr]
w,h=ims[0].size; rows=(len(ims)+cols-1)//cols
S=Image.new("RGB",(w*cols,h*rows))
for k,(i,im) in enumerate(zip(fr,ims)):
    S.paste(im,((k%cols)*w,(k//cols)*h)); dr=ImageDraw.Draw(S); x,y=(k%cols)*w,(k//cols)*h
    dr.rectangle([x,y,x+64,y+26],fill=(0,0,0)); dr.text((x+4,y+4),f"{i}s",fill=(255,255,0),font_size=20)
S.save(out,quality=85)
