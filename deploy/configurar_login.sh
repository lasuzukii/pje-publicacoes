#!/usr/bin/env bash
# Liga o login (Google e e-mail/senha) e o backup no S3, lendo a pilha "dignissimo" da AWS.
# Uso: sudo bash /opt/pje-app/src/deploy/configurar_login.sh [nome-da-pilha]
# Antes: crie a pilha com deploy/aws/dignissimo.yaml e ligue o papel "dignissimo-servidor" à instância EC2.
set -euo pipefail
ENV_FILE=/opt/pje-app/.env
PILHA=${1:-dignissimo}
[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo."; exit 1; }
/opt/pje-app/venv/bin/pip install -q -r /opt/pje-app/src/backend/requirements.txt

/opt/pje-app/venv/bin/python - "$ENV_FILE" "$PILHA" <<'PY'
import sys
import boto3
arq, pilha = sys.argv[1:]
try:
    saidas = boto3.client("cloudformation", region_name="sa-east-1").describe_stacks(StackName=pilha)["Stacks"][0]["Outputs"]
except Exception as e:  # noqa: BLE001
    sys.exit(f"Não consegui ler a pilha '{pilha}' ({e}).\n"
             "Confira se a instância está com o papel 'dignissimo-servidor' (EC2 > Ações > Segurança > Modificar função do IAM).")
o = {s["OutputKey"]: s["OutputValue"] for s in saidas}
novos = {
    "COGNITO_REGIAO": o["CognitoRegiao"], "COGNITO_POOL_ID": o["CognitoPoolId"],
    "COGNITO_CLIENTE_ID": o["CognitoClienteId"], "COGNITO_DOMINIO": o["CognitoDominio"],
    "BACKUP_S3_BUCKET": o["BucketBackup"],
}
linhas = open(arq, encoding="utf-8").read().splitlines()
saida, vistos = [], set()
for l in linhas:
    k = l.split("=", 1)[0].strip()
    if k in novos:
        saida.append(f"{k}={novos[k]}"); vistos.add(k)
    else:
        saida.append(l)
saida += [f"{k}={v}" for k, v in novos.items() if k not in vistos]
open(arq, "w", encoding="utf-8").write("\n".join(saida) + "\n")
print("Login:", novos["COGNITO_DOMINIO"]); print("Backup: s3://" + novos["BACKUP_S3_BUCKET"])
PY

systemctl restart pje-backend
sleep 2
echo "Testando o backup no S3..."
sudo -u pje bash /opt/pje-app/src/deploy/backup.sh 2>&1 | tail -3 || true
curl -s http://127.0.0.1/api/saude | grep -q '"login":{' && echo "Pronto! O app já mostra a tela de entrada." \
  || echo "O servidor ainda não mostra o login: confira o arquivo $ENV_FILE."
