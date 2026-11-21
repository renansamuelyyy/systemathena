"""Onde a Athena instala os componentes Python que ela mesma baixa (voz Kokoro, docx/xlsx/pptx…).

No Windows, no .venv da própria Athena. No Athena System o Python dela fica em /opt/athena-venv,
que é do sistema (o Senhor não pode escrever lá), então os extras vão para ~/.local/share/athena-pip
e a Athena olha essa pasta também.
"""
import os
import sys


def pasta() -> str:
    return os.path.join(os.path.expanduser("~"), ".local", "share", "athena-pip")


def ativa() -> None:
    """Põe a pasta dos extras no caminho do Python (se ela existir)."""
    p = pasta()
    if os.path.isdir(p) and p not in sys.path:
        sys.path.append(p)


def args() -> list[str]:
    """Argumentos extras do `pip install`: vazio quando dá para instalar no próprio Python da Athena."""
    if os.access(sys.prefix, os.W_OK):
        return []
    p = pasta()
    os.makedirs(p, exist_ok=True)
    ativa()
    return ["--target", p, "--upgrade"]
