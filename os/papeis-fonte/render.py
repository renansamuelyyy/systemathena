import asyncio, base64, sys, time
from playwright.async_api import async_playwright
# uso: render.py nome W H [temas]  → out/nome-claro.png, out/nome-escuro.png
nome, W, H = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
temas = sys.argv[4].split(",") if len(sys.argv) > 4 else ["claro", "escuro"]
suf = sys.argv[5] if len(sys.argv) > 5 else ""
async def main():
    src = open("lib.glsl").read() + open(f"{nome}.glsl").read() + \
        "\nvoid main(){ vec2 fc = vec2(gl_FragCoord.x, R.y - gl_FragCoord.y); vec3 c = pinta(fc); c = srgb(c); c += (h21(fc + 7.7) + h21(fc * 1.3 + 2.1) - 1.) / 255.; o = vec4(c, 1.); }"
    async with async_playwright() as p:
        b = await p.chromium.launch()
        pg = await b.new_page()
        await pg.goto("file://" + __import__("os").path.abspath("render.html") + "")
        for t in temas:
            t0 = time.time()
            url = await pg.evaluate("([s,w,h,t]) => render(s,w,h,t)", [src, W, H, 1.0 if t == "escuro" else 0.0])
            open(f"out/{nome}-{t}{suf}.png", "wb").write(base64.b64decode(url.split(",", 1)[1]))
            print(nome, t, W, H, f"{time.time()-t0:.1f}s")
        await b.close()
asyncio.run(main())
