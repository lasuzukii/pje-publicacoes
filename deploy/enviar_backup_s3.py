"""Envia as cópias de segurança do dia para o S3 (bucket em BACKUP_S3_BUCKET no .env).

Roda depois do deploy/backup.sh. As credenciais vêm do papel (IAM role) da instância EC2,
criado pelo deploy/aws/dignissimo.yaml; nenhuma chave fica no servidor.
Uso: /opt/pje-app/venv/bin/python enviar_backup_s3.py <arquivo> [<arquivo>...]
"""
from __future__ import annotations

import os
import sys
from pathlib import Path


def ler_env(caminho: str) -> dict[str, str]:
    valores: dict[str, str] = {}
    for linha in Path(caminho).read_text(encoding="utf-8").splitlines():
        if "=" in linha and not linha.lstrip().startswith("#"):
            k, v = linha.split("=", 1)
            valores[k.strip()] = v.strip()
    return valores


def main() -> int:
    env = ler_env(os.environ.get("ENV_FILE", "/opt/pje-app/.env"))
    bucket = env.get("BACKUP_S3_BUCKET", "")
    if not bucket:
        print("BACKUP_S3_BUCKET vazio: cópia só no servidor.")
        return 0
    import boto3

    s3 = boto3.client("s3", region_name=env.get("COGNITO_REGIAO") or "sa-east-1")
    for arq in sys.argv[1:]:
        p = Path(arq)
        if p.exists():
            s3.upload_file(str(p), bucket, f"backups/{p.name}", ExtraArgs={"ServerSideEncryption": "AES256"})
            print(f"Enviado para s3://{bucket}/backups/{p.name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
