"""Modelos de entrada validados (as saídas seguem docs/API.md e são dicts)."""
from __future__ import annotations

import re

from typing import Literal

from pydantic import BaseModel, Field, field_validator, model_validator

EstagiarioId = Literal["otavio", "beatriz", "caio", "helena", "joaquim"]


class PerfilEntrada(BaseModel):
    nome: str = Field(min_length=3, max_length=120)
    oab_numero: str = Field(default="", max_length=12)
    oab_uf: str = Field(default="", max_length=2)
    email: str = Field(default="", max_length=200)
    receber_email: bool = True
    estagiario: EstagiarioId | None = None  # ausente: mantém o atual (no POST, "otavio")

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
        if v and not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", v):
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


class PastasDaPublicacao(BaseModel):
    pastas: list[int] = Field(default_factory=list, max_length=50)
