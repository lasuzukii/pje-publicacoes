"""Configuração lida do ambiente (.env)."""
from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

VERSAO = "1.5.0"
CHAVE_PADRAO = "dev-chave"  # só para desenvolvimento; o instalar.sh gera uma chave aleatória


def _carregar_env(caminho: Path) -> None:
    """Lê um .env simples (CHAVE=valor) sem sobrescrever variáveis já definidas."""
    if not caminho.exists():
        return
    for linha in caminho.read_text(encoding="utf-8").splitlines():
        linha = linha.strip()
        if not linha or linha.startswith("#") or "=" not in linha:
            continue
        chave, valor = linha.split("=", 1)
        os.environ.setdefault(chave.strip(), valor.strip())


@dataclass(frozen=True)
class Config:
    api_key: str
    db_path: str
    resumo_hora: str
    fuso: str
    pje_base_url: str
    smtp_host: str
    smtp_port: int
    smtp_usuario: str
    smtp_senha: str
    smtp_remetente: str
    agendador_ativo: bool
    pje_fonte: str  # "api" (padrão) ou "fixtures" (dados de exemplo, sem rede)

    app_url: str = ""  # endereço da versão web (botão "Abrir no app" do e-mail)
    # login de cada pessoa (Amazon Cognito, com Google e e-mail/senha). Vazio = só a chave de acesso.
    cognito_regiao: str = ""
    cognito_pool_id: str = ""
    cognito_cliente_id: str = ""
    # DataJud (CNJ): dados do processo (distribuição, assunto, sigilo, movimentos). Chave vazia = chave pública.
    datajud_ativo: bool = True
    datajud_url: str = "https://api-publica.datajud.cnj.jus.br"
    datajud_api_key: str = ""
    cognito_dominio: str = ""  # ex. dignissimo.auth.sa-east-1.amazoncognito.com (tela de entrada)

    @property
    def login_ativo(self) -> bool:
        return bool(self.cognito_regiao and self.cognito_pool_id and self.cognito_cliente_id)

    @property
    def anexos_dir(self) -> str:
        return os.environ.get("ANEXOS_DIR") or str(Path(self.db_path).resolve().parent / "anexos")

    @property
    def smtp_ativo(self) -> bool:
        return bool(self.smtp_host and self.smtp_remetente)


def carregar_config() -> Config:
    _carregar_env(Path(os.environ.get("ENV_FILE", Path(__file__).resolve().parent.parent / ".env")))
    e = os.environ.get
    return Config(
        api_key=e("APP_API_KEY", CHAVE_PADRAO),
        db_path=e("DB_PATH", str(Path(__file__).resolve().parent.parent / "pje.db")),
        resumo_hora=e("RESUMO_HORA", "07:00"),
        fuso=e("FUSO", "America/Sao_Paulo"),
        pje_base_url=e("PJE_BASE_URL", "https://comunicaapi.pje.jus.br/api/v1/comunicacao"),
        smtp_host=e("SMTP_HOST", ""),
        smtp_port=int(e("SMTP_PORT", "587") or 587),
        smtp_usuario=e("SMTP_USUARIO", ""),
        smtp_senha=e("SMTP_SENHA", ""),
        smtp_remetente=e("SMTP_REMETENTE", ""),
        agendador_ativo=e("AGENDADOR_ATIVO", "1") == "1",
        app_url=e("APP_URL", ""),
        pje_fonte=e("PJE_FONTE", "api"),
        cognito_regiao=e("COGNITO_REGIAO", ""),
        cognito_pool_id=e("COGNITO_POOL_ID", ""),
        cognito_cliente_id=e("COGNITO_CLIENTE_ID", ""),
        cognito_dominio=e("COGNITO_DOMINIO", ""),
        datajud_ativo=e("DATAJUD_ATIVO", "1") == "1",
        datajud_url=e("DATAJUD_URL", "https://api-publica.datajud.cnj.jus.br"),
        datajud_api_key=e("DATAJUD_API_KEY", ""),
    )
