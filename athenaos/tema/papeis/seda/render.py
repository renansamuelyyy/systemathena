import sys, subprocess, numpy as np
SAIDA = sys.argv[1] if len(sys.argv) > 1 else "seda.mp4"
from multiprocessing import Pool
sys.argv = ["ondas.py", "1920", "1080"]
import ondas
TOT = int(__import__("os").environ.get("TOT", "900")); N = int(__import__("os").environ.get("N", TOT))
def um(f):
    rng = np.random.default_rng(f)
    q = ondas.quadro(f, TOT)*255 + rng.random((1080, 1920, 1), dtype=np.float32) - rng.random((1080, 1920, 1), dtype=np.float32) + .5
    return np.clip(q, 0, 255).astype(np.uint8).tobytes()
if __name__ == "__main__":
    out = SAIDA
    ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1920x1080", "-r", "30", "-i", "-",
        "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-tune", "film", "-pix_fmt", "yuv420p", "-g", "15", "-bf", "2",
        "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-movflags", "+faststart", "-an", out], stdin=subprocess.PIPE)
    with Pool() as p:
        for i, b in enumerate(p.imap(um, range(N), chunksize=2)):
            ff.stdin.write(b)
    ff.stdin.close(); ff.wait()
