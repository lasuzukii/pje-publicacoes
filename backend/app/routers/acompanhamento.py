"""Processos e clientes acompanhados (aba Salvas > Processos e Clientes)."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Response

from .. import repositories as repo
from ..auth import Ator, ator_atual
from ..deps import erro, get_conn, get_estado, nao_encontrado, perfil_ou_404
from ..schemas import ClienteEntrada, ProcessoEntrada, SituacaoEntrada
from ..services.sync import buscar_acompanhamento
from ..texto import so_digitos

router = APIRouter(prefix="/perfis", tags=["acompanhamento"])

# Ao começar a acompanhar, o servidor lê o Diário para trás (depois, cada leitura do perfil traz as novas).
DIAS_AO_ACOMPANHAR_PROCESSO = 365
DIAS_AO_ACOMPANHAR_CLIENTE = 90


@router.get("/{perfil_id}/processos")
def listar_processos(perfil_id: int, conn=Depends(get_conn)):
    perfil_ou_404(conn, perfil_id)
    return repo.listar_processos(conn, perfil_id)


@router.post("/{perfil_id}/processos", status_code=201)
def acompanhar_processo(perfil_id: int, dados: ProcessoEntrada, conn=Depends(get_conn), estado=Depends(get_estado)):
    perfil_ou_404(conn, perfil_id)
    novo = repo.obter_processo(conn, perfil_id, dados.numero_processo) is None
    repo.acompanhar_processo(conn, perfil_id, dados.numero_processo, estado.relogio.agora_iso())
    if novo:
        buscar_acompanhamento(conn, estado.cliente, estado.relogio, processo=dados.numero_processo,
                              dias=DIAS_AO_ACOMPANHAR_PROCESSO)
    return repo.obter_processo(conn, perfil_id, dados.numero_processo)


@router.delete("/{perfil_id}/processos/{numero}", status_code=204)
def deixar_processo(perfil_id: int, numero: str, conn=Depends(get_conn)):
    perfil_ou_404(conn, perfil_id)
    if not repo.deixar_processo(conn, perfil_id, numero):
        raise nao_encontrado("Processo")
    return Response(status_code=204)


def _numero_ou_422(numero: str) -> str:
    d = so_digitos(numero)
    if len(d) != 20:
        raise erro(422, "parametros_invalidos",
                   "Número do processo inválido (são 20 dígitos, ex.: 0001234-56.2026.8.26.0100).")
    return d


@router.get("/{perfil_id}/processos/{numero}/situacao")
def situacao(perfil_id: int, numero: str, conn=Depends(get_conn)):
    perfil_ou_404(conn, perfil_id)
    return repo.obter_situacao(conn, repo.perfis_do_escritorio(conn, perfil_id), _numero_ou_422(numero))


@router.put("/{perfil_id}/processos/{numero}/situacao")
def definir_situacao(perfil_id: int, numero: str, dados: SituacaoEntrada, conn=Depends(get_conn),
                     ator: Ator = Depends(ator_atual), estado=Depends(get_estado)):
    perfil_ou_404(conn, perfil_id)
    numero = _numero_ou_422(numero)
    perfis = repo.perfis_do_escritorio(conn, perfil_id)
    valores = dados.model_dump()
    valores["encerramento"] = dados.encerramento.isoformat() if dados.encerramento else None
    repo.definir_situacao(conn, perfis, numero, valores, ator.autor, estado.relogio.agora_iso())
    return repo.obter_situacao(conn, perfis, numero)


@router.get("/{perfil_id}/clientes")
def listar_clientes(perfil_id: int, conn=Depends(get_conn)):
    perfil_ou_404(conn, perfil_id)
    return repo.listar_clientes(conn, perfil_id)


@router.post("/{perfil_id}/clientes", status_code=201)
def acompanhar_cliente(perfil_id: int, dados: ClienteEntrada, conn=Depends(get_conn), estado=Depends(get_estado)):
    perfil_ou_404(conn, perfil_id)
    antes = {c["id"] for c in repo.listar_clientes(conn, perfil_id)}
    cid = repo.acompanhar_cliente(conn, perfil_id, dados.nome, estado.relogio.agora_iso())
    if cid not in antes:
        buscar_acompanhamento(conn, estado.cliente, estado.relogio, parte=dados.nome, dias=DIAS_AO_ACOMPANHAR_CLIENTE)
    return repo.obter_cliente(conn, perfil_id, cid)


@router.delete("/{perfil_id}/clientes/{cliente_id}", status_code=204)
def deixar_cliente(perfil_id: int, cliente_id: int, conn=Depends(get_conn)):
    perfil_ou_404(conn, perfil_id)
    if not repo.deixar_cliente(conn, perfil_id, cliente_id):
        raise nao_encontrado("Cliente")
    return Response(status_code=204)
