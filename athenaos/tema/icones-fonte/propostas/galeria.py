import math, subprocess, sys
sys.path.insert(0,'/home/claude/systemathena/athenaos/motions/fonte'); sys.path.insert(0,'/home/claude/systemathena/athenaos/tema')
from motor import SQ
from molde import moldar
from PIL import Image
CORES=["#FF2D55","#FF9500","#FFD60A","#30D158","#0A84FF","#BF5AF2"]
def svg(nome,defs,corpo,fundo):
    s=f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><defs>
<clipPath id="sq"><path d="{SQ}"/></clipPath>
<linearGradient id="topo" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".22"/><stop offset=".5" stop-color="#fff" stop-opacity="0"/></linearGradient>
<filter id="sb" x="-30%" y="-30%" width="160%" height="170%"><feDropShadow dx="0" dy="14" stdDeviation="18" flood-color="#1a1030" flood-opacity=".22"/></filter>
{defs}</defs><g clip-path="url(#sq)">{fundo}{corpo}<rect width="1024" height="1024" fill="url(#topo)"/></g>
<path d="{SQ}" fill="none" stroke="#000" stroke-opacity=".08" stroke-width="2"/></svg>'''
    open(nome+'.svg','w').write(s); subprocess.run(['rsvg-convert','-w','512','-h','512',nome+'.svg','-o',nome+'.png'],check=True)
    return Image.open(nome+'.png')
claro='<rect width="1024" height="1024" fill="url(#bg)"/>'
bgc='<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#ECEEF3"/></linearGradient>'
# 1) Bolhas translúcidas: 6 círculos grandes que se misturam (multiplicar), ocupando ~80% da placa
c1="".join(f'<circle cx="{512+170*math.cos(math.radians(-90+k*60)):.1f}" cy="{512+170*math.sin(math.radians(-90+k*60)):.1f}" r="205" fill="{c}" fill-opacity=".62"/>' for k,c in enumerate(CORES))
v1=svg('v1',bgc,f'<g filter="url(#sb)"><g style="isolation:isolate">{c1}</g></g>',claro)
# 4) Vitral: as mesmas bolhas, mais vivas, multiplicando as cores (centro escuro) e um ponto branco no meio
c4="".join(f'<circle cx="{512+170*math.cos(math.radians(-90+k*60)):.1f}" cy="{512+170*math.sin(math.radians(-90+k*60)):.1f}" r="215" fill="{c}" fill-opacity=".82" style="mix-blend-mode:multiply"/>' for k,c in enumerate(CORES))
v4=svg('v4',bgc,f'<g filter="url(#sb)"><g style="isolation:isolate">{c4}</g></g><circle cx="512" cy="512" r="20" fill="#fff"/>',claro)
# 2) Íris: 6 lâminas curvas em volta de um centro (diafragma de câmera), cada uma de uma cor
def lamina(k):
    a=math.radians(k*60)
    pts=[]
    R=380;r=95
    p=lambda ang,rr:(512+rr*math.cos(ang),512+rr*math.sin(ang))
    x0,y0=p(a,r); x1,y1=p(a+math.radians(70),R); x2,y2=p(a+math.radians(128),R*.93)
    return f'<path d="M{x0:.1f} {y0:.1f} Q{p(a+math.radians(10),R*.85)[0]:.1f} {p(a+math.radians(10),R*.85)[1]:.1f} {x1:.1f} {y1:.1f} A{R} {R} 0 0 1 {x2:.1f} {y2:.1f} Q{p(a+math.radians(60),r*1.6)[0]:.1f} {p(a+math.radians(60),r*1.6)[1]:.1f} {p(a+math.radians(60),r)[0]:.1f} {p(a+math.radians(60),r)[1]:.1f} Z" fill="{CORES[k]}" fill-opacity=".88" style="mix-blend-mode:multiply" stroke="#fff" stroke-opacity=".35" stroke-width="4"/>'
v2=svg('v2',bgc,'<g filter="url(#sb)"><g style="isolation:isolate">'+"".join(lamina(k) for k in range(6))+'</g></g>',claro)
# 3) Fotos empilhadas: duas fotos inclinadas (paisagem com sol), sobre fundo em degradê colorido
bg3='<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FF5E8A"/><stop offset=".5" stop-color="#B05CFF"/><stop offset="1" stop-color="#2F7BFF"/></linearGradient><linearGradient id="ceu" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#6CC8FF"/><stop offset="1" stop-color="#CDEBFF"/></linearGradient><linearGradient id="ceu2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFB36B"/><stop offset="1" stop-color="#FFE3B0"/></linearGradient><clipPath id="f1"><rect x="262" y="262" width="500" height="400" rx="20"/></clipPath><clipPath id="f2"><rect x="262" y="262" width="500" height="400" rx="20"/></clipPath>'
def foto(rot,ceu,mont,cl):
    return (f'<g transform="rotate({rot} 512 540)" filter="url(#sb)"><rect x="232" y="232" width="560" height="520" rx="40" fill="#fff"/>'
            f'<g clip-path="url(#{cl})"><rect x="262" y="262" width="500" height="400" fill="url(#{ceu})"/><circle cx="640" cy="360" r="52" fill="#FFD60A"/>'
            f'<path d="M262 600 L400 440 L500 540 L590 450 L762 620 V662 H262Z" fill="{mont}"/><path d="M262 640 Q512 580 762 640 V662 H262Z" fill="#1E9E58"/></g></g>')
v3=svg('v3',bg3,foto(-9,'ceu2','#E0765C','f1')+foto(6,'ceu','#3BB273','f2'),claro)
W=300;img=Image.new('RGBA',(W*3+40,W+20),(246,247,250,255))
for k,v in enumerate((v1,v2,v3)): img.alpha_composite(moldar(v).resize((W,W),Image.LANCZOS),(10+k*(W+10),10))
img.save('/tmp/g3/galeria3.png')
v4.save('/tmp/g3/v4.png')
