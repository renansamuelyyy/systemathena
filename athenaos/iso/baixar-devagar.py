# SOMENTE TESTE: um download: o arquivo cresce aos poucos, na velocidade de uma internet boa; para se o sistema disser que não há espaço
import sys, time
a, b, t, n = open(sys.argv[1], "rb"), open(sys.argv[2], "wb"), time.time(), 0
try:
    while c := a.read(1 << 20): b.write(c); b.flush(); n += len(c); time.sleep(max(0, t + n / (float(sys.argv[3]) * 1e6) - time.time()))
    print("inteiro", n >> 20, "MB em", round(time.time() - t), "s")
except OSError as e: print("parou em", n >> 20, "MB:", e.strerror)
