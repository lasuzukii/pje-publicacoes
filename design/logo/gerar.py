"""Gera todos os ícones e imagens do logo a partir de logo.py.

Uso (na raiz do repositório): pip install cairosvg pillow && python design/logo/gerar.py
"""
from __future__ import annotations

import io
import sys
from pathlib import Path

import cairosvg
from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from logo import svg  # noqa: E402

RAIZ = Path(__file__).resolve().parents[2]
FRONT = RAIZ / "frontend"
CREME = "#F5F0EA"
PAPEL = "#FBF8F3"  # miolo do documento: deixa o logo legível em fundo escuro


def png(svg_txt: str, lado: int) -> Image.Image:
    dados = cairosvg.svg2png(bytestring=svg_txt.encode(), output_width=lado, output_height=lado)
    return Image.open(io.BytesIO(dados)).convert("RGBA")


def salvar(img: Image.Image, caminho: Path) -> None:
    caminho.parent.mkdir(parents=True, exist_ok=True)
    img.save(caminho)
    print(caminho.relative_to(RAIZ))


# Fontes vetoriais
(RAIZ / "design/logo/logo.svg").write_text(svg(papel=PAPEL, margem=0.02))
(RAIZ / "design/logo/logo-fundo-creme.svg").write_text(svg(fundo=CREME, margem=0.4377))
(FRONT / "web/logo.svg").write_text(svg(papel=PAPEL, margem=0.02))

# Logo sem fundo (com o miolo claro) para o app e o site
transparente = svg(papel=PAPEL, margem=0.02)
salvar(png(transparente, 512), FRONT / "assets/logo/logo.png")
salvar(png(transparente, 256), RAIZ / "backend/app/static/logo.png")

# Ícone quadrado arredondado (PWA, Windows, Android antigo, favicon)
arredondado = svg(fundo=CREME, margem=0.17, raio=0.22)
cheio = svg(fundo=CREME, margem=0.40)  # área segura de ícones "maskable"/adaptativos
salvar(png(arredondado, 32), FRONT / "web/favicon.png")
salvar(png(arredondado, 192), FRONT / "web/icons/Icon-192.png")
salvar(png(arredondado, 512), FRONT / "web/icons/Icon-512.png")
salvar(png(cheio, 192), FRONT / "web/icons/Icon-maskable-192.png")
salvar(png(cheio, 512), FRONT / "web/icons/Icon-maskable-512.png")
salvar(png(svg(fundo=CREME, margem=0.2), 180), FRONT / "web/icons/apple-touch-icon.png")

# Android: ícone antigo + adaptativo (frente transparente, fundo creme)
res = FRONT / "android/app/src/main/res"
densidades = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
frente = svg(margem=0.42)  # 108dp com o desenho dentro dos 66dp seguros
for nome, f in densidades.items():
    salvar(png(arredondado, round(48 * f)), res / f"mipmap-{nome}/ic_launcher.png")
    salvar(png(frente, round(108 * f)), res / f"mipmap-{nome}/ic_launcher_foreground.png")
    salvar(png(svg(margem=0.02), round(96 * f)), res / f"drawable-{nome}/logo_abertura.png")

# Windows: .ico com vários tamanhos
ico = png(arredondado, 256)
caminho = FRONT / "windows/runner/resources/app_icon.ico"
ico.save(caminho, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
print(caminho.relative_to(RAIZ))

# Prévia para conferir tudo de uma vez
salvar(png(svg(fundo=CREME, margem=0.4377), 1024), RAIZ / "design/logo/logo-1024.png")
