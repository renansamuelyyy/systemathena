# Athena "Seda": camadas de seda iluminadas (normal + luz difusa + brilho especular) que ondulam devagar.
# Loop perfeito: toda fase depende de t = 2π·quadro/total com harmônicas inteiras, então o último quadro emenda no primeiro.
import numpy as np, sys
W, H = int(sys.argv[1]), int(sys.argv[2])
y, x = np.mgrid[0:H, 0:W].astype(np.float32)
u = x / W; v = y / H                                  # 0..1 nos dois eixos
L = np.array([-0.45, -0.60, 0.66]); L /= np.linalg.norm(L)      # luz vindo do alto à esquerda
V = np.array([0, 0, 1.0]); Hv = (L + V) / np.linalg.norm(L + V)
def sig(z): return 1/(1+np.exp(-np.clip(z, -40, 40)))
CAMADAS = [  # borda: (altura, inclinação, [(amp, freq, fase, harm)]), relevo, cor, opacidade, maciez da borda, brilho
    dict(borda=(.40, -.12, [(.05, 1.6, .4, 1), (.02, 3.3, 2.0, 2)]), relevo=[(.030, 1.1, .9, 1.0, 1), (.010, 2.3, -1.4, 2.0, 1)],
         cor=(.36, .52, .95), op=.70, mac=.030, esp=.18),
    dict(borda=(.56, -.34, [(.07, 1.3, 1.6, 1), (.025, 2.9, .3, 1)]), relevo=[(.045, 1.0, 1.2, .3, 1), (.014, 2.2, -1.6, 1.4, 1)],
         cor=(.10, .30, .86), op=.92, mac=.010, esp=.40),
    dict(borda=(.68, -.48, [(.06, 1.1, 3.3, 1), (.025, 2.4, 1.2, 1)]), relevo=[(.050, .9, 1.4, 2.0, 1), (.015, 2.0, -1.2, .7, 1)],
         cor=(.16, .52, 1.00), op=.94, mac=.007, esp=.55),
    dict(borda=(.86, -.28, [(.05, 1.4, 5.0, 1), (.02, 3.1, 2.4, 1)]), relevo=[(.045, 1.1, 1.0, 4.0, 1), (.012, 2.5, -1.5, 2.6, 1)],
         cor=(.05, .17, .58), op=.97, mac=.009, esp=.35),
]
def quadro(f, total):
    t = 2*np.pi*f/total
    g = v[..., None]
    c0 = np.array([.30, .52, .88]); c1 = np.array([.70, .78, .96]); c2 = np.array([.99, .90, .80])
    img = np.where(g < .5, c0 + (c1-c0)*(g/.5), c1 + (c2-c1)*np.clip((g-.5)/.5, 0, 1))
    img = img + np.exp(-(((u-.18)**2)/.05 + ((v-.35)**2)/.05))[..., None]*np.array([.18, .14, .06])
    for k, cam in enumerate(CAMADAS):
        a0, incl, ondas = cam["borda"]
        c = a0 + incl*(u-.5)
        for amp, fr, fa, h in ondas: c = c + amp*np.sin(2*np.pi*fr*u/2 + fa + h*t)
        # relevo do tecido e suas derivadas (a normal sai daqui)
        hz = 0; hx = 0; hy = 0
        for amp, fu, fv, fa, h in cam["relevo"]:
            arg = 2*np.pi*(fu*u + fv*(v-c)) + fa + h*t
            hz = hz + amp*np.sin(arg); hx = hx + amp*2*np.pi*fu*np.cos(arg); hy = hy + amp*2*np.pi*fv*np.cos(arg)
        d = v - c                                            # >0: dentro da camada
        rolo = .035*np.exp(-np.clip(d, 0, None)/.04)                            # a borda enrola um pouco (dá volume)
        hy = hy - rolo/.04
        n = np.stack([-hx*1.0, -hy*1.0, np.ones_like(hx)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True)
        dif = np.clip(n @ L, 0, 1); esp = np.clip(n @ Hv, 0, 1)**10
        cor = np.array(cam["cor"])
        prof = np.clip(d/.35, 0, 1)[..., None]                # mais fundo = mais escuro e saturado
        tom = cor*(.38 + .95*dif[..., None])*(1-.35*prof) + esp[..., None]*cam["esp"]*np.array([.80, .84, .90])
        # sombra que a camada projeta na de trás, logo acima da borda
        somb = .22*sig((d+.0)/.02)*np.exp(-np.clip(-d, 0, None)/.05)
        somb = (.10 if k else .03)*np.exp(-((d+.012)/.03)**2)
        img = img*(1-somb[..., None])
        alfa = (cam["op"]*sig(d/cam["mac"]*0.9))[..., None]
        img = img*(1-alfa) + tom*alfa
        aro = np.exp(-((d-.004)/.006)**2)*(.5+.5*dif)          # fio de luz na borda
        img = img + aro[..., None]*np.array([.80, .88, 1.0])*.22*cam["op"]
    vin = 1 - .20*((u-.5)**2*1.6 + (v-.45)**2*1.2)
    img = img*vin[..., None]
    img = np.where(img < .78, img, .78 + .22*np.tanh((img-.78)/.22))   # ombro suave: brilho não estoura
    return np.clip(img, 0, 1)
if __name__ == "__main__":
    from PIL import Image
    f = int(sys.argv[3]); tot = int(sys.argv[4])
    Image.fromarray((quadro(f, tot)*255+.5).astype(np.uint8)).save(sys.argv[5])
