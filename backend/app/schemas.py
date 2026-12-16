"""Modelos de entrada validados (as saídas seguem docs/API.md e são dicts)."""
from __future__ import annotations

import re
from datetime import date
from typing import Literal

from pydantic import BaseModel, Field, field_validator, model_validator

from .texto import email_valido

IconeEstagiario = Literal["penteado", "coque", "cachos", "chanel", "careca", "trancas", "grisalha", "veu", "barbudo",
                          "topete"]
CorEstagiario = Literal["marinho", "vinho", "verde", "petroleo", "ameixa", "grafite", "terracota", "oliva"]


class PerfilEntrada(BaseModel):
    nome: str = Field(min_length=3, max_length=120)
    oab_numero: str = Field(default="", max_length=12)
    oab_uf: str = Field(default="", max_length=2)
    email: str = Field(default="", max_length=200)
    receber_email: bool = True
    # estagiário montado pelo usuário; ausente = mantém o atual (no POST: Pedro, penteado, marinho)
    estagiario_nome: str | None = Field(default=None, max_length=60)
    estagiario_icone: IconeEstagiario | None = None
    estagiario_cor: CorEstagiario | None = None
    resumo_hora: str | None = Field(default=None, pattern=r"^([01]\d|2[0-3]):[0-5]\d$")  # ausente = mantém
    tratamento: Literal["doutor", "doutora"] | None = None  # saudação do e-mail; ausente = mantém (padrão doutor)

    @field_validator("estagiario_nome")
    @classmethod
    def _estagiario_nome(cls, v: str | None) -> str | None:
        if v is None:
            return None
        v = " ".join(v.split())
        if len(v) > 30:
            raise ValueError("O nome do estagiário pode ter até 30 caracteres.")
        return v or "Pedro"

    @field_validator("nome")
    @classmethod
    def _nome(cls, v: str) -> str:
        v = " ".join(v.split())
        if len(v) < 3:
            raise ValueError("Informe o nome completo.")
        return v

    @field_validator("oab_numero")
    @classmethod
    def _oab(cls, v: str) -> str:
        v = re.sub(r"\D", "", v)
        return v.lstrip("0") or ("" if not v else "0")

    @field_validator("oab_uf")
    @classmethod
    def _uf(cls, v: str) -> str:
        v = v.strip().upper()
        if v and not re.fullmatch(r"[A-Z]{2}", v):
            raise ValueError("UF inválida.")
        return v

    @field_validator("email")
    @classmethod
    def _email(cls, v: str) -> str:
        v = v.strip()
        if v and not email_valido(v):
            raise ValueError("E-mail inválido.")
        return v

    @model_validator(mode="after")
    def _uf_obrigatoria(self):
        if self.oab_numero and not self.oab_uf:
            raise ValueError("Informe a UF da OAB.")
        return self


class MarcasEntrada(BaseModel):
    lida: bool | None = None
    favorita: bool | None = None
    nota: str | None = Field(default=None, max_length=5000)
    # data final do prazo corrigida (AAAA-MM-DD); null volta para a calculada. Ausente = mantém.
    prazo_data: date | None = None
    # true confirma que o prazo (data atual) está certo; false desfaz. Ausente = mantém.
    prazo_confirmado: bool | None = None


class PastaEntrada(BaseModel):
    nome: str = Field(min_length=1, max_length=60)
    cor: str = Field(default="", max_length=9)

    @field_validator("nome")
    @classmethod
    def _nome(cls, v: str) -> str:
        v = " ".join(v.split())
        if not v:
            raise ValueError("Dê um nome para a pasta.")
        return v

    @field_validator("cor")
    @classmethod
    def _cor(cls, v: str) -> str:
        v = v.strip()
        if v and not re.fullmatch(r"#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?", v):
            raise ValueError("Cor inválida (use #RRGGBB).")
        return v.upper()


class EncaminharEntrada(BaseModel):
    para: list[str] = Field(min_length=1, max_length=10)
    mensagem: str = Field(default="", max_length=2000)
    incluir_nota: bool = False
    incluir_anexos: bool = True

    @field_validator("para", mode="before")
    @classmethod
    def _lista(cls, v):
        if isinstance(v, str):
            v = [x for x in re.split(r"[,;\s]+", v) if x]
        return v

    @field_validator("para")
    @classmethod
    def _emails(cls, v: list[str]) -> list[str]:
        v = [x.strip() for x in v]
        for x in v:
            if not email_valido(x):
                raise ValueError(f"E-mail inválido: {x}")
        return v


class PastasDaPublicacao(BaseModel):
    pastas: list[int] = Field(default_factory=list, max_length=50)



class AnotacaoEntrada(BaseModel):
    texto: str = Field(default="", max_length=10000)
    # colegas do escritório mencionados com @ (ids de Conta, ex. "u_12"): cada um recebe uma notificação
    mencoes: list[str] = Field(default_factory=list, max_length=30)

    @field_validator("texto")
    @classmethod
    def _texto(cls, v: str) -> str:
        return v.strip()


class ProcessoEntrada(BaseModel):
    numero_processo: str = Field(min_length=1, max_length=40)

    @field_validator("numero_processo")
    @classmethod
    def _numero(cls, v: str) -> str:
        d = re.sub(r"\D", "", v)
        if len(d) != 20:
            raise ValueError("Número do processo inválido (são 20 dígitos, ex.: 0001234-56.2026.8.26.0100).")
        return d


class SituacaoEntrada(BaseModel):
    """Situação do processo (ficha do processo). Texto vazio = não definido."""

    status: str = Field(default="", max_length=60)
    fase: str = Field(default="", max_length=60)
    decisao: str = Field(default="", max_length=60)
    encerramento: date | None = None

    @field_validator("status", "fase", "decisao")
    @classmethod
    def _limpar(cls, v: str) -> str:
        return " ".join(v.split())


class ClienteEntrada(BaseModel):
    nome: str = Field(min_length=1, max_length=150)

    @field_validator("nome")
    @classmethod
    def _nome(cls, v: str) -> str:
        v = " ".join(v.split())
        if len(re.sub(r"\W", "", v)) < 3:
            raise ValueError("Escreva o nome do cliente (pelo menos 3 letras).")
        return v
