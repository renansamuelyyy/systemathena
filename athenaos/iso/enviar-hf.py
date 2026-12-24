#!/usr/bin/env python3
"""Manda a ISO para o repositório privado do Renan no Hugging Face (<usuário>/athenaos-iso).
A chave vem só do segredo HF_TOKEN do GitHub (nunca aparece no registro). Fica só a ISO mais nova."""
import os, sys
from huggingface_hub import HfApi, CommitOperationDelete

iso, sha = sys.argv[1], sys.argv[2]
api = HfApi(token=os.environ["HF_TOKEN"])
usuario = api.whoami()["name"]
repo = f"{usuario}/athenaos-iso"
api.create_repo(repo, repo_type="model", private=True, exist_ok=True)
assert api.repo_info(repo).private, "o repositório da ISO precisa ser privado"

nome = os.path.basename(iso)
leia = f"""# Athena OS — ISO

* **{nome}** — grave num pendrive (8 GB ou mais) com o balenaEtcher ou o Rufus (modo "imagem DD"/ISO).
* **{nome}.sha256** — a impressão digital da ISO. No Windows: `certutil -hashfile {nome} SHA256`
  e confira se o código é igual ao do arquivo.

A Athena roda direto do pendrive (com ou sem guardar o que você faz) e também pode ser instalada no SSD pelo instalador.
Gravar a ISO apaga tudo o que estiver no pendrive.
Se o PC não der partida pelo pendrive, desligue o "Secure Boot" no BIOS/UEFI (a partida assinada vem numa próxima versão).
"""
open("/tmp/LEIA-ME.md", "w").write(leia)
api.upload_file(path_or_fileobj=sha, path_in_repo=nome + ".sha256", repo_id=repo, commit_message="impressão digital da ISO")
api.upload_file(path_or_fileobj="/tmp/LEIA-ME.md", path_in_repo="README.md", repo_id=repo, commit_message="leia-me")
api.upload_file(path_or_fileobj=iso, path_in_repo=nome, repo_id=repo, commit_message=f"ISO {nome}")
info = api.get_paths_info(repo, [nome])[0]
assert info.size == os.path.getsize(iso), "a ISO não chegou inteira"
# a ISO antiga só sai depois que a nova chegou inteira
antigas = [f for f in api.list_repo_files(repo) if f.endswith((".iso", ".sha256")) and f not in (nome, nome + ".sha256")]
if antigas:
    api.create_commit(repo, operations=[CommitOperationDelete(path_in_repo=f) for f in antigas],
                      commit_message="tira as ISOs antigas")
print("ATHENA_ISO_ENVIADA", repo, nome, getattr(info, "size", "?"), "bytes", "privado" if api.repo_info(repo).private else "PUBLICO")
