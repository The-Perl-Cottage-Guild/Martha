"""Generate Martha's neutral, original default packaging artwork (Pillow)."""
from pathlib import Path
from PIL import Image, ImageDraw
from math import sqrt, sin, cos, pi
import struct
root=Path(__file__).resolve().parents[1]/'share'/'default-artwork'
root.mkdir(exist_ok=True)
# Subdued deep teal tile, fine gold rim and an ivory pearl. Draw at 4x and
# downsample independently, preserving clarity and alpha at Windows icon sizes.
def icon(n):
    N=n*4
    im=Image.new('RGBA',(N,N))
    dr=ImageDraw.Draw(im)
    m=N*.075
    dr.rounded_rectangle((m,m,N-m-1,N-m-1),radius=N*.19,fill=(20,61,65,255),outline=(190,160,96,255),width=max(2,int(N*.035)))
    cx,cy=N*.50,N*.47
    R=N*.282
    # Pearl shading, with subtle warm highlights and cool shadow.
    for y in range(int(cy-R),int(cy+R)+1):
        for x in range(int(cx-R),int(cx+R)+1):
            px,py=(x-cx)/R,(y-cy)/R
            z=1-px*px-py*py
            if z>=0:
                lum=max(0,min(1,(sqrt(z)*.83-px*.34-py*.43+.22)))
                im.putpixel((x,y),tuple(int(a+(b-a)*lum) for a,b in [(125,255),(150,250),(150,228)])+(255,))
    dr=ImageDraw.Draw(im)
    dr.arc((N*.22,N*.27,N*.78,N*.79),15,165,fill=(198,170,110,255),width=max(2,int(N*.035)))
    return im.resize((n,n),Image.Resampling.LANCZOS)
# Independent DIBs with per-pixel alpha and AND masks. Compatible with rcedit.
sizes=[16,24,32,48,64,128,256]
directory=b'';payload=b'';offset=6+16*len(sizes)
for n in sizes:
    im=icon(n)
    xor=b'';mask=b''
    for y in range(n-1,-1,-1):
        m=bytearray(((n+31)//32)*4)
        for x in range(n):
            r,g,b,a=im.getpixel((x,y));xor+=bytes((b,g,r,a))
            if a==0:m[x//8]|=128>>(x%8)
        mask+=m
    dib=struct.pack('<IIIHHIIIIII',40,n,n*2,1,32,0,len(xor)+len(mask),0,0,0,0)+xor+mask
    directory+=struct.pack('<BBBBHHII',n%256,n%256,0,0,1,32,len(dib),offset)
    payload+=dib;offset+=len(dib)
(root/'application.ico').write_bytes(struct.pack('<HHH',0,1,len(sizes))+directory+payload)
def wizard(w,h):
    im=Image.new('RGB',(w,h))
    for y in range(h):
        for x in range(w):
            k=(x/w*.18+y/h*.13)
            im.putpixel((x,y),(int(18+42*k),int(55+70*k),int(60+65*k)))
    d=ImageDraw.Draw(im)
    if h>w:
        for i in range(3):
            off=round(w*(.18+i*.19))
            d.arc((-w*2+off,h*.31-off,w*2+off,h*1.38-off),185,285,fill=(75+i*9,105+i*6,103+i*5),width=1)
        d.rectangle((0,h-5,w,h-1),fill=(191,163,108))
    n=int(w*(.62 if h>w else .9)); mark=icon(n)
    im.paste(mark,((w-n)//2,(int(h*.42)-n//2) if h>w else (h-n)//2),mark)
    return im
wizard(164,314).save(root/'welcome.bmp')
wizard(55,55).save(root/'header.bmp')
