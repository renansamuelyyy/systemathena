import sys; sys.path.insert(0,'/home/claude/systemathena/athenaos/motions')
from ajustar import *
from PIL import Image
def render96(pasta,k,enc,modelo,v):
    im=compor(pasta,montar(modelo,v),res=RES); m=geo(k)[0]
    kk=enc[0]/RES; M=np.float32([[kk,0,enc[1]],[0,kk,enc[2]]])
    return cv2.warpAffine(premult(im),M,(96,96),flags=cv2.INTER_LINEAR)[m:96-m,m:96-m]
def painel(pasta,k,enc,modelo,lista,arq,z=3):
    rows=[]
    for i,v in lista:
        q=quadro(k,i); r=render96(pasta,k,enc,modelo,v)
        d=np.clip(np.abs(r-q)[...,:3].sum(2)*255*3,0,255).astype(np.uint8)
        n=q.shape[0]
        row=Image.new('RGB',(3*n*z+20,n*z))
        row.paste(Image.fromarray((np.clip(q[...,:3],0,1)*255).astype(np.uint8)).resize((n*z,n*z),Image.NEAREST),(0,0))
        row.paste(Image.fromarray((np.clip(r[...,:3],0,1)*255).astype(np.uint8)).resize((n*z,n*z),Image.NEAREST),(n*z+10,0))
        row.paste(Image.fromarray(d).resize((n*z,n*z),Image.NEAREST).convert('RGB'),(2*n*z+20,0))
        rows.append(row)
    W=Image.new('RGB',(rows[0].width,sum(r.height+6 for r in rows)),'white'); y=0
    for r in rows: W.paste(r,(0,y)); y+=r.height+6
    W.save(arq)
