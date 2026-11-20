"""
Sistema de "skills": arquivos .md soltos na pasta skills/ são lidos e
injetados no prompt de sistema como conhecimento/instruções extras.

Para adicionar uma skill nova, basta criar um arquivo
skills/minha_skill.md com instruções em texto livre — o agente passa
a considerá-las automaticamente na próxima conversa.
"""
import os
import caminhos

SKILLS_DIR = caminhos.SKILLS


def load_skills() -> str:
    if not os.path.isdir(SKILLS_DIR):
        return ""

    chunks = []
    for name in sorted(os.listdir(SKILLS_DIR)):
        if not name.endswith(".md"):
            continue
        path = os.path.join(SKILLS_DIR, name)
        with open(path, "r", encoding="utf-8") as f:
            content = f.read().strip()
        if content:
            chunks.append(f"## Skill: {name[:-3]}\n{content}")

    if not chunks:
        return ""

    return (
        "Você tem acesso às seguintes skills adicionais. Use-as quando "
        "forem relevantes para o pedido do usuário:\n\n" + "\n\n".join(chunks)
    )
