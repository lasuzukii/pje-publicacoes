"""Cinco estagiários novos, no mesmo estilo (usa gerar_base)."""
import math
import sys

sys.path.insert(0, str(__import__('pathlib').Path(__file__).resolve().parent))
from gerar import Retrato, poly, tom, TODOS  # noqa: E402


def trancas():
    r = Retrato(66, '#8d5a3b', '#9c8a70')
    cab = '#24170f'
    r.terno('#3e3550', camisa='#efe7da')
    # trança caindo sobre o ombro direito (atrás do rosto, na frente do corpo)
    elos = []
    x, y = 338, 250
    for i in range(9):
        elos.append((x, y))
        x += 6 - i * 0.4
        y += 26
    r.desenhar_rosto(blush=0.12)
    r.olhos(iris='#2a180f', delineado=True, olhar=-1)
    r.sobrancelhas('#1a110c', grossa=1.1, arqueada=4)
    r.boca('#7a3a2e', sorriso=1.5)
    forma = [(178, 236), (172, 168), (190, 116), (232, 92), (286, 92),
             (326, 112), (344, 160), (346, 250), (332, 188), (308, 148),
             (256, 140), (214, 146), (192, 176)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=18, area=(170, 88, 346, 220))
    # repartido no meio, puxado para trás
    r.mechas(r.rosto, [(256, 142), (232, 120), (206, 130), (190, 180)], cab,
             n=6, dx=-3, dy=2, varia=0.15)
    r.mechas(r.rosto, [(258, 142), (284, 120), (312, 130), (334, 190)], cab,
             n=6, dx=3, dy=2, varia=0.15)
    for k, (ex, ey) in enumerate(elos):
        lado = -1 if k % 2 else 1
        r.frente.append(
            f'<ellipse cx="{ex + lado * 5:.0f}" cy="{ey:.0f}" rx="17" ry="15" '
            f'fill="{tom(cab, 0.05 if lado > 0 else -0.02)}" '
            f'transform="rotate({lado * 25} {ex:.0f} {ey:.0f})"/>')
        r.frente.append(
            f'<path d="M{ex - 10:.0f} {ey - 4:.0f} Q{ex:.0f} {ey + 6:.0f} '
            f'{ex + 12:.0f} {ey - 2:.0f}" stroke="{tom(cab, 0.2)}" '
            'stroke-width="1.6" fill="none" stroke-opacity="0.7"/>')
    ux, uy = elos[-1]
    r.frente.append(f'<rect x="{ux - 8:.0f}" y="{uy + 10:.0f}" width="18" '
                    'height="8" rx="3" fill="#c49a46"/>')
    r.frente.append(poly([(ux - 6, uy + 18), (ux + 10, uy + 18),
                          (ux + 14, uy + 40), (ux - 10, uy + 40)], cab))
    # brincos pequenos
    for cx in (r.x(181) - 10, r.x(331) + 10):
        r.frente.append(f'<circle cx="{cx}" cy="294" r="5" fill="#d8b25a"/>')
    return r


def grisalha():
    r = Retrato(77, '#e2b495', '#7d8a9a')
    cab = '#c9c5bf'
    r.terno('#2f4a5a', camisa='#f1ece2')
    # colar de pérolas
    for i in range(13):
        a = math.radians(200 + i * 11.5)
        px, py = 256 + 46 * math.cos(a) * -1, 430 + 26 * math.sin(a) * -1
        r.corpo.append(f'<circle cx="{px:.0f}" cy="{py:.0f}" r="5" '
                       'fill="#f4efe6" stroke="#cfc7b8" stroke-width="1"/>')
    r.desenhar_rosto(rugas=True, maquiagem=True, blush=0.16)
    r.olhos(iris='#4b5c6a', delineado=True, olhar=1)
    r.sobrancelhas('#a59f97', grossa=0.9, arqueada=5)
    r.boca('#b0585a', sorriso=1.2)
    # cabelo curto grisalho, volumoso no alto
    forma = [(176, 250), (170, 170), (186, 112), (226, 82), (290, 80),
             (332, 104), (348, 168), (344, 250), (330, 190), (312, 150),
             (268, 132), (226, 144), (196, 176)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=24, area=(168, 78, 350, 250))
    r.mechas(r.rosto, [(200, 108), (240, 84), (296, 86), (336, 126)], cab,
             n=9, dx=-1, dy=5, varia=0.18, largura=2.4)
    r.mechas(r.rosto, [(232, 140), (262, 126), (300, 136), (320, 170)],
             tom(cab, -0.12), n=4, dx=0, dy=-4, largura=1.6, opac=0.8)
    # óculos gatinho
    for lado, cx in ((-1, r.x(222)), (1, r.x(290))):
        r.frente.append(
            f'<path d="M{cx - 28} 236 Q{cx} 228 {cx + 28} 236 L{cx + 24} 258 '
            f'Q{cx} 270 {cx - 24} 258 Z" fill="#fff" fill-opacity="0.08" '
            'stroke="#5a2a3a" stroke-width="4.5"/>')
        canto = cx + lado * 28
        r.frente.append(poly([(canto, 236), (canto + lado * 10, 226),
                              (canto - lado * 2, 244)], '#5a2a3a'))
    r.frente.append('<path d="M247 240 Q256 234 265 240" stroke="#5a2a3a" '
                    'stroke-width="4" fill="none"/>')
    return r


def veu():
    r = Retrato(88, '#c68e6c', '#8b9e8c')
    pano = '#4a5d78'
    r.terno('#3a3a40', camisa='#efe7dc')
    # véu: cobre a cabeça, contorna o rosto e cai sobre os ombros
    manto = [(150, 520), (140, 420), (150, 300), (160, 200), (190, 118),
             (238, 86), (290, 86), (334, 116), (360, 196), (366, 300),
             (372, 420), (362, 520)]
    r.atras.append(poly(manto, tom(pano, -0.06)))
    r.defs.append(f'<clipPath id="manto">{poly(manto, "#000")}</clipPath>')
    r.blocos(r.atras, 'manto', pano, n=26, area=(140, 90, 372, 520))
    r.desenhar_rosto(maquiagem=True, blush=0.18)
    r.olhos(iris='#3a2414', delineado=True, olhar=0)
    r.sobrancelhas('#2a1a12', grossa=1.0, arqueada=4)
    r.boca('#9a4a44', sorriso=1.5)
    # moldura do véu em volta do rosto (na frente do cabelo/testa)
    frente = [(168, 300), (172, 190), (198, 128), (240, 104), (288, 104),
              (326, 128), (344, 190), (346, 300), (330, 230), (318, 168),
              (290, 146), (256, 140), (222, 146), (196, 168), (184, 230)]
    r.rosto.append(poly(frente, pano))
    r.defs.append(f'<clipPath id="veu">{poly(frente, "#000")}</clipPath>')
    r.blocos(r.rosto, 'veu', pano, n=20, area=(166, 100, 348, 300))
    r.mechas(r.rosto, [(184, 290), (180, 200), (210, 130), (256, 116)],
             tom(pano, 0.12), n=4, dx=4, dy=2, largura=2, opac=0.6)
    r.mechas(r.rosto, [(330, 290), (334, 200), (304, 130), (258, 116)],
             tom(pano, -0.1), n=4, dx=-4, dy=2, largura=2, opac=0.6)
    # dobra no pescoço
    r.frente.append(poly([(188, 360), (226, 392), (256, 404), (290, 392),
                          (330, 356), (340, 410), (300, 440), (256, 448),
                          (212, 440), (176, 410)], tom(pano, 0.04)))
    r.mechas(r.frente, [(186, 384), (220, 420), (292, 420), (332, 380)],
             tom(pano, -0.12), n=4, dx=0, dy=12, largura=2, opac=0.6)
    # alfinete
    r.frente.append('<circle cx="318" cy="404" r="6" fill="#d8b25a"/>')
    return r


def barbudo():
    r = Retrato(99, '#d29a74', '#6f7f74', rosto_largura=1.03)
    cab = '#3a2418'
    r.terno('#283848', camisa='#dfe6ee', gravata='#7a2f2f')
    r.desenhar_rosto(blush=0.08)
    # barba cheia
    X = r.x
    barba_pts = [(X(184), 250), (X(190), 300), (X(204), 344), (X(226), 376),
                 (246, 398), (266, 398), (X(286), 376), (X(308), 344),
                 (X(322), 300), (X(328), 250), (X(318), 290), (298, 318),
                 (280, 326), (280, 312), (256, 304), (232, 312), (232, 326),
                 (214, 318), (X(194), 290)]
    r.rosto.append(poly(barba_pts, cab))
    r.defs.append(f'<clipPath id="barba">{poly(barba_pts, "#000")}</clipPath>')
    r.blocos(r.rosto, 'barba', cab, n=26, area=(180, 250, 332, 400),
             tam=(8, 22))
    for _ in range(90):
        bx = r.r.uniform(186, 326)
        by = r.r.uniform(280, 396)
        r.rosto.append(
            f'<path d="M{bx:.0f} {by:.0f} l{r.r.uniform(-2, 2):.1f} 6" '
            f'stroke="{tom(cab, r.r.uniform(-0.1, 0.2))}" stroke-width="1.4" '
            'clip-path="url(#barba)"/>')
    r.olhos(iris='#3d6a5a', olhar=1)
    r.sobrancelhas('#2a1a10', grossa=1.5, arqueada=1)
    r.boca('#9a5a4a', sorriso=1)
    r.rosto.append(poly([(224, 328), (246, 318), (256, 322), (266, 318),
                         (288, 328), (276, 336), (256, 330), (236, 336)],
                        tom(cab, -0.04)))
    # cabelo curto com laterais raspadas
    forma = [(184, 210), (182, 156), (200, 114), (240, 94), (288, 94),
             (324, 112), (338, 156), (334, 210), (322, 162), (296, 144),
             (256, 140), (216, 144), (194, 164)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=16, area=(180, 90, 340, 200))
    r.mechas(r.rosto, [(206, 112), (240, 96), (290, 98), (324, 120)], cab,
             n=8, dx=0, dy=5, varia=0.16)
    for lado in (-1, 1):
        x0 = 256 + lado * 74
        r.rosto.append(poly([(x0, 170), (x0 + lado * 8, 190),
                             (x0 + lado * 8, 236), (x0, 236)],
                            tom(cab, 0.2), 0.6))
    return r


def topete():
    r = Retrato(111, '#e8c3a0', '#a08c7c', rosto_largura=0.98)
    cab = '#141414'
    r.terno('#5a5a5e', camisa='#f2efe8', listrada='#9aa6c0')
    r.desenhar_rosto(blush=0.14)
    r.olhos(iris='#2a1a10', olhar=-1)
    r.sobrancelhas('#121212', grossa=1.1, arqueada=1)
    r.boca('#b06a5c', sorriso=2)
    # topete alto penteado para trás
    forma = [(182, 214), (180, 150), (194, 96), (230, 62), (282, 56),
             (326, 78), (342, 128), (336, 214), (324, 160), (298, 138),
             (252, 134), (212, 142), (192, 168)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=18, area=(178, 54, 344, 200))
    r.mechas(r.rosto, [(206, 140), (204, 96), (246, 66), (300, 70)], cab,
             n=8, dx=3, dy=3, varia=0.25, largura=2.4)
    r.mechas(r.rosto, [(222, 124), (236, 80), (282, 68), (318, 96)],
             tom(cab, 0.25), n=3, dx=3, dy=4, largura=1.3, opac=0.7)
    # óculos retangulares finos
    for cx in (r.x(222), r.x(290)):
        r.frente.append(f'<rect x="{cx - 28}" y="232" width="56" height="30" '
                        'rx="3" fill="#e9e3d8" fill-opacity="0.1" '
                        'stroke="#3a3a3a" stroke-width="3"/>')
    r.frente.append('<path d="M250 242 L262 242" stroke="#3a3a3a" '
                    'stroke-width="3"/>')
    return r


NOVOS = {'trancas': trancas, 'grisalha': grisalha, 'veu': veu,
         'barbudo': barbudo, 'topete': topete}

if __name__ == '__main__':
    destino = sys.argv[1]
    fundo = len(sys.argv) < 3 or sys.argv[2] != 'transparente'
    for nome, f in {**TODOS, **NOVOS}.items():
        with open(f'{destino}/estagiario-{nome}.svg', 'w') as arq:
            arq.write(f().svg(com_fundo=fundo))
