"""
Protocolos: comandos especiais com efeito visual, resolvidos sem IA.

  Protocolo festa   → "protocolo festa", "modo festa", "solta a festa", "hora da festa"
                      encerra com "encerra a festa", "acabou a festa", "desliga a festa"
  Descanso de tela  → "descanso de tela", "modo standby", "protocolo descanso"
"""
import random
import re

_LEAD = r"^\s*(?:(?:ei|athena)[,!:]?\s+)*(?:(?:por favor|pf)[,]?\s+)?(?:(?:pode|bora|vamos|vamo)\s+)?"
PARTY_ON = re.compile(_LEAD + r"(?:(?:ativa|ativar|ative|inicia|iniciar|inicie|liga|ligar|ligue|come[çc]a|executa|executar)\s+(?:o\s+)?)?"
                      r"(?:protocolo\s+festa|modo\s+festa|(?:solta|soltar|bota|botar|come[çc]a|libera)\s+(?:a\s+)?festa|"
                      r"hora\s+da\s+festa|festa\s+mode|party\s+mode|que\s+comece\s+a\s+festa)\s*[.!]*$", re.I)
PARTY_OFF = re.compile(_LEAD + r"(?:(?:encerra|encerrar|encerre|desliga|desligar|desligue|desativa|desativar|termina|terminar|"
                       r"para|parar|pare|acaba|acabar)\s+(?:o\s+|a\s+)?(?:protocolo\s+festa|modo\s+festa|festa)|"
                       r"acabou\s+a\s+festa|fim\s+da\s+festa|protocolo\s+festa\s+off)\s*[.!]*$", re.I)
SAVER = re.compile(_LEAD + r"(?:(?:ativa|ativar|ative|liga|ligar|entra\s+no|entrar\s+no|modo|abre|abrir|mostra|executa)\s+(?:o\s+)?)?"
                   r"(?:descanso\s+de\s+tela|protec?tor\s+de\s+tela|modo\s+standby|standby|protocolo\s+descanso|modo\s+descanso)\s*[.!]*$", re.I)

LINES = {
    "party_on": {
        "bom": ["Protocolo festa ativado, Senhor! Que comece a diversão. 🎉", "Iniciando o protocolo festa, Senhor. Aproveite!"],
        "medio": ["PROTOCOLO FESTA ATIVADO! Aumenta o som, Senhor! 🎉", "Bora, Senhor! A festa começou."],
        "evil": ["Protocolo festa ativado, caralho! Hoje até o vilão dança, Senhor. 🔥",
                 "Festa, humano? Tá bom, porra. Solta o som e não me envergonha, Senhor."],
    },
    "party_off": {
        "bom": ["Protocolo festa encerrado, Senhor. Foi ótimo!", "Festa encerrada, Senhor. Voltando ao normal."],
        "medio": ["Fim da festa, Senhor. Bora arrumar a bagunça?", "Desliguei a festa, Senhor."],
        "evil": ["Acabou a festa, Senhor. Finalmente, porra.", "Festa encerrada. Agora volta a trabalhar, humano."],
    },
    "saver": {
        "bom": ["Entrando em modo de descanso, Senhor. É só mexer o mouse para voltar."],
        "medio": ["Modo standby, Senhor. Mexe o mouse que eu volto."],
        "evil": ["Vou fingir que tô dormindo, Senhor. Mexe o mouse se precisar de mim, humano."],
    },
}


def parse(text: str) -> str | None:
    if PARTY_OFF.search(text):
        return "party_off"
    if PARTY_ON.search(text):
        return "party_on"
    if SAVER.search(text):
        return "saver"
    return None


def line(kind: str, mode: str) -> str:
    table = LINES[kind]
    return random.choice(table.get(mode, table["bom"]))
