import sys, glob
from PIL import Image
k=sys.argv[1]
fs=sorted(glob.glob(f'/tmp/vid_{k}/*.png'))
sel=[fs[i] for i in range(0,len(fs),max(1,len(fs)//10))][:10]
ims=[Image.open(f) for f in sel]; w,h=ims[0].size
G=Image.new('RGB',(w*2,h*5),(255,255,255))
for n,im in enumerate(ims): G.paste(im,((n%2)*w,(n//2)*h))
G.resize((w,int(h*2.5))).save(f'/tmp/grid_{k}.png')
