"""
Transcrição de voz pelo Whisper do Groq (gratuito, usa a mesma GROQ_API_KEY).

O navegador grava o que você fala, manda o áudio para /api/transcribe e o
texto volta para a caixa de mensagem. Sem GROQ_API_KEY, a interface usa o
reconhecimento de voz do próprio navegador (só Chrome/Edge).

Limites gratuitos do Groq para o Whisper: cerca de 20 pedidos por minuto e
2.000 por dia, bem mais do que uma pessoa fala.
"""
import os
import re

import requests

URL = "https://api.groq.com/openai/v1/audio/transcriptions"

# Frases que o Whisper costuma "inventar" quando o áudio é só ruído ou silêncio
HALLUCINATIONS = re.compile(
    r"^\s*(legendas? (pela|por) .*|obrigad[oa]( por assistir)?[.!]*|tchau[.!]*|"
    r"inscreva-se.*|amara\.org.*|\.+|thank you[.!]*|thanks for watching[.!]*|you)\s*$", re.I)


def enabled() -> bool:
    return bool(os.environ.get("GROQ_API_KEY", "").strip())


def transcribe(data: bytes, mime: str) -> str:
    ext = "webm" if "webm" in mime else "ogg" if "ogg" in mime else "mp4" if "mp4" in mime else "wav"
    model = os.environ.get("GROQ_STT_MODEL", "").strip() or "whisper-large-v3-turbo"
    r = requests.post(
        URL,
        headers={"Authorization": f"Bearer {os.environ['GROQ_API_KEY'].strip()}"},
        files={"file": (f"voz.{ext}", data, mime or "audio/webm")},
        data={"model": model, "language": "pt", "response_format": "json", "temperature": "0",
              # ajuda o Whisper a escrever certo os nomes que você mais usa
              "prompt": "Athena, toca uma música. Pesquisa na internet. Cria uma imagem."},
        timeout=60,
    )
    if r.status_code == 429:
        raise RuntimeError("limite do Groq atingido para voz; espere um minuto")
    if r.status_code in (401, 403):
        raise RuntimeError("o Groq recusou a chave (GROQ_API_KEY)")
    if not r.ok:
        raise RuntimeError(f"Groq respondeu {r.status_code}: {r.text[:150]}")
    text = (r.json().get("text") or "").strip()
    return "" if HALLUCINATIONS.match(text) else text
