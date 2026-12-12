"""Gera as fotos do estagiário usadas no e-mail: desenho sobre círculo no fundo claro de cada cor.

Uso (precisa de Pillow, só no desenvolvimento):
    python tools/gerar_fotos_estagiario.py <pasta com estagiario-<icone>.png>
Saída: app/static/estagiarios/<icone>-<cor>.png (80 px = 40 px em telas de alta densidade).
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from app.services.estagiarios import CORES, ICONES  # noqa: E402

TAM = 80
ESCALA = 4  # desenha maior e reduz, para bordas suaves


def gerar(origem: Path, destino: Path) -> None:
    destino.mkdir(parents=True, exist_ok=True)
    for velho in destino.glob("*.png"):
        velho.unlink()
    for icone in ICONES:
        desenho = Image.open(origem / f"estagiario-{icone}.png").convert("RGBA")
        grande = TAM * ESCALA
        desenho = desenho.resize((grande, grande), Image.LANCZOS)
        for cor_id, cor in CORES.items():
            base = Image.new("RGBA", (grande, grande), (0, 0, 0, 0))
            mascara = Image.new("L", (grande, grande), 0)
            ImageDraw.Draw(mascara).ellipse((0, 0, grande - 1, grande - 1), fill=255)
            fundo = Image.new("RGBA", (grande, grande), cor.fundo)
            base.paste(fundo, (0, 0), mascara)
            base.alpha_composite(desenho)
            # recorta o desenho no círculo
            final = Image.new("RGBA", (grande, grande), (0, 0, 0, 0))
            final.paste(base, (0, 0), mascara)
            final.resize((TAM, TAM), Image.LANCZOS).save(destino / f"{icone}-{cor_id}.png", optimize=True)


if __name__ == "__main__":
    gerar(Path(sys.argv[1]), Path(__file__).resolve().parent.parent / "app" / "static" / "estagiarios")
