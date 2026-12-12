"""Gera os retratos facetados dos estagiários em SVG (512x512)."""
import colorsys
import math
import random
import sys

W = 512


def hx(c):
    c = c.lstrip('#')
    return tuple(int(c[i:i + 2], 16) / 255 for i in (0, 2, 4))


def tom(c, dl=0.0, ds=0.0, dh=0.0):
    r, g, b = hx(c)
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    h = (h + dh) % 1
    l = min(1, max(0, l + dl))
    s = min(1, max(0, s + ds))
    r, g, b = colorsys.hls_to_rgb(h, l, s)
    return '#%02x%02x%02x' % (round(r * 255), round(g * 255), round(b * 255))


def poly(pts, fill, op=1.0, extra=''):
    p = ' '.join(f'{x:.1f},{y:.1f}' for x, y in pts)
    o = f' fill-opacity="{op}"' if op < 1 else ''
    return f'<polygon points="{p}" fill="{fill}"{o} {extra}/>'


def espelho(pts):
    return [(2 * 256 - x, y) for x, y in pts]


def simetrico(esq):
    """esq: pontos do lado esquerdo de cima para baixo (sem o centro)."""
    return esq + list(reversed(espelho(esq)))


class Retrato:
    def __init__(self, semente, pele, fundo, rosto_largura=1.0, queixo=1.0):
        self.r = random.Random(semente)
        self.pele = pele
        self.fundo = fundo
        self.lw = rosto_largura
        self.qx = queixo
        self.fundo_el = []
        self.atras = []
        self.corpo = []
        self.rosto = []
        self.frente = []
        self.defs = []

    def x(self, v):
        return 256 + (v - 256) * self.lw

    # ---------------- rosto ----------------
    def desenhar_rosto(self, sardas=False, rugas=False, maquiagem=False,
                       blush=0.18):
        p = self.pele
        X = self.x
        q = self.qx
        contorno = simetrico([
            (X(214), 128), (X(190), 158), (X(181), 205), (X(183), 262),
            (X(192), 312), (X(206), 345 * q + 0 * (1 - q)),
            (X(226), 372), (X(246), 386)])
        sombra = tom(p, -0.10, -0.02)
        sombra2 = tom(p, -0.17, -0.02)
        luz = tom(p, 0.06, -0.02)
        luz2 = tom(p, 0.11, -0.04)

        # orelhas
        for lado in (1, -1):
            ox = 256 + lado * (X(181) - 256 + 2)
            orelha = [(ox, 232), (ox - lado * 16, 226), (ox - lado * 20, 250),
                      (ox - lado * 12, 284), (ox, 290)]
            self.rosto.append(poly(orelha, sombra if lado < 0 else p))
            self.rosto.append(poly([(ox - lado * 4, 240), (ox - lado * 12, 238),
                                    (ox - lado * 13, 262), (ox - lado * 5, 274)],
                                   sombra2, 0.7))

        # pescoço
        pesc = [(228, 340), (284, 340), (290, 452), (222, 452)]
        self.rosto.append(poly(pesc, sombra))
        self.rosto.append(poly([(228, 360), (252, 372), (246, 452), (222, 452)],
                               p, 0.9))
        self.rosto.append(poly([(226, 368), (286, 368), (288, 404), (256, 392),
                                (224, 404)], sombra2, 0.85))

        self.rosto.append(poly(contorno, p))
        # plano de sombra do lado direito
        self.rosto.append(poly([
            (296, 126), (X(322), 158), (X(331), 205), (X(329), 262),
            (X(320), 312), (X(306), 345), (X(286), 372), (266, 386),
            (264, 352), (284, 330), (296, 300), (300, 250), (298, 200)],
            sombra, 0.9))
        self.rosto.append(poly([
            (X(331), 205), (X(329), 262), (X(320), 312), (X(306), 345),
            (304, 320), (314, 270), (316, 215)], sombra2, 0.7))
        # testa
        self.rosto.append(poly([(224, 132), (290, 130), (296, 176), (258, 200),
                                (222, 184)], luz))
        self.rosto.append(poly([(236, 140), (270, 138), (272, 170), (240, 176)],
                               luz2, 0.7))
        # maçã do rosto esquerda
        self.rosto.append(poly([(X(190), 262), (238, 268), (242, 304),
                                (X(204), 316)], luz))
        self.rosto.append(poly([(X(186), 214), (214, 228), (206, 262),
                                (X(184), 258)], luz, 0.6))
        # mandíbula esquerda
        self.rosto.append(poly([(X(192), 312), (X(214), 330), (234, 368),
                                (X(226), 372), (X(206), 345)], sombra, 0.6))
        # queixo
        self.rosto.append(poly([(238, 356), (264, 354), (268, 384), (256, 388),
                                (244, 384)], luz))
        self.rosto.append(poly([(236, 352), (276, 352), (268, 360), (244, 360)],
                               sombra, 0.6))
        # blocos de textura (pixelados, como pinceladas quadradas)
        for _ in range(26):
            bx = self.r.uniform(200, 312)
            by = self.r.uniform(140, 370)
            bw = self.r.uniform(8, 22)
            bh = self.r.uniform(6, 16)
            c = self.r.choice([luz, sombra, luz2, tom(p, 0, 0.08, -0.01)])
            self.rosto.append(
                f'<rect x="{bx:.0f}" y="{by:.0f}" width="{bw:.0f}" '
                f'height="{bh:.0f}" fill="{c}" fill-opacity="'
                f'{self.r.uniform(0.18, 0.4):.2f}" clip-path="url(#rosto)"/>')
        self.defs.append(f'<clipPath id="rosto">{poly(contorno, "#000")}'
                         '</clipPath>')
        # blush
        for bx in (200, 282):
            self.rosto.append(
                f'<rect x="{bx}" y="276" width="30" height="16" '
                f'fill="#c0563f" fill-opacity="{blush}"/>')
        if sardas:
            for _ in range(34):
                fx = self.r.choice([self.r.uniform(204, 240),
                                    self.r.uniform(270, 306)])
                fy = self.r.uniform(262, 300)
                s = self.r.uniform(2, 3.6)
                self.rosto.append(
                    f'<rect x="{fx:.1f}" y="{fy:.1f}" width="{s:.1f}" '
                    f'height="{s * 0.8:.1f}" fill="{tom(p, -0.25, 0.1)}" '
                    'fill-opacity="0.55"/>')
        if rugas:
            for lado in (1, -1):
                bx = 256 + lado * 58
                self.rosto.append(
                    f'<path d="M{bx} 262 l{lado * 10} 6 M{bx - lado * 2} 270 '
                    f'l{lado * 10} 6" stroke="{sombra2}" stroke-width="1.6" '
                    'fill="none" stroke-opacity="0.7"/>')
            self.rosto.append(
                f'<path d="M232 160 L280 158 M236 172 L276 171" '
                f'stroke="{sombra}" stroke-width="2" fill="none"/>')
            for lado in (1, -1):
                self.rosto.append(
                    f'<path d="M{256 + lado * 20} 300 L{256 + lado * 32} 336" '
                    f'stroke="{sombra2}" stroke-width="2" fill="none" '
                    'stroke-opacity="0.6"/>')

        # nariz (levemente caricato: comprido e marcado)
        self.rosto.append(poly([(250, 214), (262, 214), (266, 292), (246, 294)],
                               luz2, 0.8))
        self.rosto.append(poly([(262, 214), (272, 228), (284, 298), (266, 302)],
                               sombra, 0.9))
        self.rosto.append(poly([(240, 294), (268, 290), (282, 300), (270, 312),
                                (256, 316), (236, 306)], tom(p, -0.04)))
        self.rosto.append(poly([(236, 306), (256, 316), (270, 312), (282, 300),
                                (276, 314), (256, 322), (240, 314)], sombra2))
        self.rosto.append(poly([(246, 296), (262, 294), (262, 302), (248, 304)],
                               luz2, 0.8))
        # filtro
        self.rosto.append(poly([(250, 322), (264, 322), (266, 332), (248, 332)],
                               sombra, 0.5))

    def olhos(self, iris='#4a3020', delineado=False, olhar=0, cansado=False):
        p = self.pele
        X = self.x
        for lado, cx in ((-1, X(222)), (1, X(290))):
            cy = 246
            # pálpebra/sombra
            self.rosto.append(poly([(cx - 24, cy - 2), (cx - 8, cy - 16),
                                    (cx + 14, cy - 15), (cx + 26, cy - 2)],
                                   tom(p, -0.12, 0.02), 0.7))
            branco = (f'M{cx - 22} {cy} Q{cx - 4} {cy - 13} {cx + 22} {cy - 1} '
                      f'Q{cx + 2} {cy + 9} {cx - 22} {cy} Z')
            self.rosto.append(f'<path d="{branco}" fill="#efe6da"/>')
            self.defs.append(f'<clipPath id="olho{lado}"><path d="{branco}"/>'
                             '</clipPath>')
            ix = cx + olhar
            self.rosto.append(
                f'<g clip-path="url(#olho{lado})">'
                f'<circle cx="{ix}" cy="{cy - 2}" r="8.5" fill="{iris}"/>'
                f'<circle cx="{ix}" cy="{cy - 2}" r="3.8" fill="#1d1410"/>'
                f'<rect x="{ix - 5}" y="{cy - 7}" width="3.5" height="3" '
                f'fill="#fff" fill-opacity="0.85"/>'
                f'<rect x="{cx - 24}" y="{cy - 14}" width="50" height="8" '
                f'fill="{tom(p, -0.2)}" fill-opacity="0.35"/></g>')
            asa = 10 if delineado else 3
            ext = cx + lado * 0
            linha = (f'M{cx - 23} {cy + 1} Q{cx - 4} {cy - 14} {cx + 23} {cy - 2}'
                     if lado > 0 else
                     f'M{cx + 23} {cy - 1} Q{cx + 4} {cy - 14} {cx - 23} {cy + 1}')
            self.rosto.append(f'<path d="{linha}" stroke="#20150f" '
                              'stroke-width="3.4" fill="none" '
                              'stroke-linecap="round"/>')
            canto = cx + lado * 23
            self.rosto.append(poly([(canto, cy - 3 + (lado < 0) * 3),
                                    (canto + lado * asa, cy - 5 - asa * 0.4),
                                    (canto, cy + 1)], '#20150f'))
            if cansado:
                self.rosto.append(
                    f'<path d="M{cx - 18} {cy + 9} Q{cx} {cy + 15} {cx + 18} '
                    f'{cy + 8}" stroke="{tom(p, -0.2)}" stroke-width="1.8" '
                    'fill="none" stroke-opacity="0.7"/>')

    def sobrancelhas(self, cor, grossa=1.0, arqueada=0):
        X = self.x
        for lado in (-1, 1):
            cx = X(222) if lado < 0 else X(290)
            t = 5 * grossa
            if lado < 0:
                pts = [(cx - 28, 226), (cx - 6, 212 - arqueada), (cx + 22, 216),
                       (cx + 22, 216 + t), (cx - 6, 212 + t - arqueada),
                       (cx - 26, 228 + t * 0.5)]
            else:
                pts = [(cx + 28, 226), (cx + 6, 212 - arqueada), (cx - 22, 216),
                       (cx - 22, 216 + t), (cx + 6, 212 + t - arqueada),
                       (cx + 26, 228 + t * 0.5)]
            self.rosto.append(poly(pts, cor))
            for i in range(5):
                a = cx - lado * 16 + lado * i * 7
                self.rosto.append(
                    f'<path d="M{a} {219 + t / 2} l{lado * 9} -5" '
                    f'stroke="{tom(cor, 0.12)}" stroke-width="1.2" '
                    'stroke-opacity="0.7"/>')

    def boca(self, cor, sorriso=0.0, fechada=True):
        s = sorriso
        sup = [(232, 340 - s), (246, 333), (256, 336), (266, 333),
               (280, 340 - s), (256, 343)]
        inf = [(234, 341 - s), (278, 341 - s), (270, 353), (256, 356),
               (242, 353)]
        self.rosto.append(poly(inf, tom(cor, 0.06)))
        self.rosto.append(poly([(246, 344), (262, 344), (260, 350), (248, 350)],
                               tom(cor, 0.16), 0.8))
        self.rosto.append(poly(sup, tom(cor, -0.06)))
        self.rosto.append(f'<path d="M{231} {340 - s} Q256 {346 + s * 0.6} '
                          f'{281} {340 - s}" stroke="{tom(cor, -0.3)}" '
                          'stroke-width="2" fill="none"/>')

    # ---------------- corpo ----------------
    def terno(self, cor, camisa='#ece6dc', gravata=None, borboleta=None,
              listrada=None, gola_alta=False):
        c = cor
        luz = tom(c, 0.07)
        som = tom(c, -0.07)
        ombros = [(40, 512), (62, 468), (118, 438), (206, 420), (256, 470),
                  (306, 420), (394, 438), (450, 468), (472, 512)]
        self.corpo.append(poly(ombros, c))
        self.corpo.append(poly([(62, 468), (118, 438), (170, 430), (130, 512),
                                (40, 512)], luz))
        self.corpo.append(poly([(394, 438), (450, 468), (472, 512), (380, 512),
                                (350, 430)], som))
        # camisa
        cam = [(214, 418), (256, 494), (298, 418), (290, 440), (256, 512),
               (222, 440)]
        self.corpo.append(poly([(214, 418), (298, 418), (300, 512),
                                (212, 512)], camisa))
        if listrada:
            for i in range(9):
                y = 432 + i * 10
                self.corpo.append(
                    f'<rect x="212" y="{y}" width="88" height="4" '
                    f'fill="{listrada}" clip-path="url(#peito)"/>')
            self.defs.append('<clipPath id="peito"><polygon points="214,418 '
                             '298,418 300,512 212,512"/></clipPath>')
        # gola da camisa
        self.corpo.append(poly([(222, 410), (256, 452), (232, 466), (210, 424)],
                               tom(camisa, 0.03)))
        self.corpo.append(poly([(290, 410), (256, 452), (280, 466), (302, 424)],
                               tom(camisa, -0.06)))
        if gravata:
            self.corpo.append(poly([(248, 452), (264, 452), (268, 466),
                                    (256, 472), (244, 466)], tom(gravata, -0.05)))
            self.corpo.append(poly([(246, 470), (266, 470), (274, 512),
                                    (238, 512)], gravata))
            self.corpo.append(poly([(256, 470), (266, 470), (274, 512),
                                    (256, 512)], tom(gravata, -0.08)))
        if borboleta:
            b = borboleta
            self.corpo.append(poly([(230, 446), (256, 458), (230, 472)], b))
            self.corpo.append(poly([(282, 446), (256, 458), (282, 472)],
                                   tom(b, -0.08)))
            self.corpo.append(poly([(250, 451), (262, 451), (262, 465),
                                    (250, 465)], tom(b, -0.15)))
        # lapelas
        self.corpo.append(poly([(206, 420), (256, 512), (196, 512), (176, 470),
                                (196, 452), (176, 436)], luz))
        self.corpo.append(poly([(306, 420), (256, 512), (316, 512), (336, 470),
                                (316, 452), (336, 436)], som))
        self.corpo.append(poly([(176, 436), (196, 452), (176, 470), (166, 448)],
                               tom(c, 0.12)))
        # textura do tecido
        for _ in range(18):
            bx = self.r.uniform(60, 450)
            by = self.r.uniform(445, 505)
            self.corpo.append(
                f'<rect x="{bx:.0f}" y="{by:.0f}" width="{self.r.uniform(10, 30):.0f}"'
                f' height="{self.r.uniform(4, 10):.0f}" fill="'
                f'{self.r.choice([luz, som])}" fill-opacity="0.35" '
                'clip-path="url(#ombros)"/>')
        self.defs.append(f'<clipPath id="ombros">{poly(ombros, "#000")}'
                         '</clipPath>')

    # ---------------- cabelo ----------------
    def mechas(self, camada, pontos, cor, n=8, dx=0.0, dy=4.0, largura=2.2,
               opac=0.9, varia=0.08):
        """Feixe de linhas paralelas seguindo uma curva Bézier cúbica."""
        (x0, y0), (x1, y1), (x2, y2), (x3, y3) = pontos
        for i in range(n):
            ox = dx * i + self.r.uniform(-1, 1)
            oy = dy * i + self.r.uniform(-1, 1)
            c = tom(cor, self.r.uniform(-varia, varia))
            d = (f'M{x0 + ox:.1f} {y0 + oy:.1f} C{x1 + ox:.1f} {y1 + oy:.1f} '
                 f'{x2 + ox:.1f} {y2 + oy:.1f} {x3 + ox:.1f} {y3 + oy:.1f}')
            camada.append(f'<path d="{d}" stroke="{c}" stroke-width="{largura}" '
                          f'fill="none" stroke-opacity="{opac}" '
                          'stroke-linecap="round"/>')

    def blocos(self, camada, clip, cor, n=20, area=(120, 60, 390, 420),
               tam=(14, 40)):
        x0, y0, x1, y1 = area
        for _ in range(n):
            w = self.r.uniform(*tam)
            h = self.r.uniform(tam[0] * 0.5, tam[1] * 0.6)
            c = tom(cor, self.r.uniform(-0.08, 0.12))
            camada.append(
                f'<rect x="{self.r.uniform(x0, x1):.0f}" '
                f'y="{self.r.uniform(y0, y1):.0f}" width="{w:.0f}" '
                f'height="{h:.0f}" fill="{c}" fill-opacity="'
                f'{self.r.uniform(0.25, 0.55):.2f}" clip-path="url(#{clip})"/>')

    def svg(self, com_fundo=True, recorte_circular=True):
        partes = []
        partes.append('<?xml version="1.0" encoding="UTF-8"?>')
        partes.append(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" '
                      f'height="{W}" viewBox="0 0 {W} {W}">')
        self.defs.append('<clipPath id="circulo"><circle cx="256" cy="256" '
                         'r="256"/></clipPath>')
        partes.append('<defs>' + ''.join(self.defs) + '</defs>')
        g = 'clip-path="url(#circulo)"' if recorte_circular else ''
        partes.append(f'<g {g}>')
        if com_fundo:
            partes.append(f'<rect width="{W}" height="{W}" fill="{self.fundo}"/>')
            partes.append(f'<polygon points="0,0 300,0 0,340" '
                          f'fill="{tom(self.fundo, 0.04)}"/>')
            partes.extend(self.fundo_el)
        partes.append('<g transform="translate(256 262) scale(1.12) '
                      'translate(-256 -250)">')
        partes.extend(self.atras)
        partes.append('<g transform="translate(0 -20)">')
        partes.extend(self.corpo)
        partes.append('</g>')
        partes.extend(self.rosto)
        partes.extend(self.frente)
        partes.append('</g></g></svg>')
        return '\n'.join(partes)


# ======================================================================
def penteado():
    r = Retrato(11, '#d9a582', '#7f8f86', rosto_largura=0.97)
    cab = '#3b2a20'
    r.terno('#3a4250', gravata='#9a5b3a')
    r.desenhar_rosto(blush=0.12)
    r.olhos(iris='#5a4030')
    r.sobrancelhas('#2c1f17', grossa=1.2, arqueada=2)
    r.boca('#b0705c', sorriso=1)
    forma = [(176, 222), (176, 160), (196, 112), (236, 90), (290, 88),
             (326, 104), (342, 140), (338, 220), (326, 168), (300, 140),
             (250, 132), (210, 150), (190, 180)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=22, area=(170, 80, 340, 200))
    # repartido à esquerda, mechas indo para a direita
    r.mechas(r.rosto, [(214, 96), (250, 84), (300, 90), (340, 132)], cab,
             n=10, dx=-1, dy=4, varia=0.14)
    r.mechas(r.rosto, [(206, 102), (196, 120), (186, 150), (180, 200)], cab,
             n=6, dx=3, dy=1, varia=0.12)
    r.mechas(r.rosto, [(232, 90), (284, 78), (330, 98), (344, 146)],
             tom(cab, 0.15), n=3, dx=1, dy=-3, largura=1.3, opac=0.7)
    # óculos quadrados
    for cx in (r.x(222), r.x(290)):
        r.frente.append(f'<rect x="{cx - 29}" y="226" width="58" height="40" '
                        'rx="4" fill="#e9e3d8" fill-opacity="0.12" '
                        'stroke="#1e1a18" stroke-width="5"/>')
        r.frente.append(f'<polygon points="{cx - 20},232 {cx - 8},232 '
                        f'{cx - 22},258" fill="#fff" fill-opacity="0.18"/>')
    r.frente.append('<path d="M247 240 Q256 233 265 240" stroke="#1e1a18" '
                    'stroke-width="5" fill="none"/>')
    return r


def coque():
    r = Retrato(22, '#b67c58', '#a27c6a')
    cab = '#2a1d17'
    r.terno('#4a3c3a', listrada='#c9a08a')
    # coque atrás da cabeça
    r.atras.append(f'<circle cx="256" cy="72" r="46" fill="{cab}"/>')
    r.defs.append('<clipPath id="coque"><circle cx="256" cy="72" r="46"/>'
                  '</clipPath>')
    r.blocos(r.atras, 'coque', cab, n=10, area=(210, 26, 300, 116))
    for k in range(6):
        a0 = k * 60
        r.mechas(r.atras, [
            (256 + 40 * math.cos(math.radians(a0)), 72 + 40 * math.sin(math.radians(a0))),
            (256 + 50 * math.cos(math.radians(a0 + 40)), 72 + 50 * math.sin(math.radians(a0 + 40))),
            (256 + 30 * math.cos(math.radians(a0 + 100)), 72 + 30 * math.sin(math.radians(a0 + 100))),
            (256 + 10 * math.cos(math.radians(a0 + 140)), 72 + 10 * math.sin(math.radians(a0 + 140)))],
            cab, n=3, dx=1.5, dy=1.5, largura=1.6, varia=0.15)
    r.desenhar_rosto(maquiagem=True, blush=0.2)
    r.olhos(iris='#3a2414', delineado=True, olhar=1)
    r.sobrancelhas('#1e1410', grossa=1.0, arqueada=5)
    r.boca('#9a4a3c', sorriso=1.5)
    forma = [(180, 230), (178, 170), (196, 126), (232, 104), (280, 102),
             (318, 120), (336, 160), (334, 230), (322, 172), (296, 142),
             (256, 136), (216, 144), (192, 174)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=18, area=(176, 96, 340, 200))
    # puxado para trás
    r.mechas(r.rosto, [(256, 138), (226, 124), (208, 112), (236, 104)], cab,
             n=6, dx=-5, dy=2, varia=0.16)
    r.mechas(r.rosto, [(258, 138), (288, 124), (306, 112), (276, 104)], cab,
             n=6, dx=5, dy=2, varia=0.16)
    r.mechas(r.rosto, [(184, 220), (180, 170), (200, 128), (240, 106)], cab,
             n=4, dx=4, dy=2, varia=0.16, largura=1.6)
    # brincos de argola
    for cx in (r.x(181) - 10, r.x(331) + 10):
        r.frente.append(f'<circle cx="{cx}" cy="300" r="10" fill="none" '
                        'stroke="#c49a46" stroke-width="3.5"/>')
    # óculos redondos
    for cx in (r.x(222), r.x(290)):
        r.frente.append(f'<circle cx="{cx}" cy="246" r="25" fill="#fff" '
                        'fill-opacity="0.08" stroke="#6b3f26" '
                        'stroke-width="4"/>')
    r.frente.append('<path d="M247 242 Q256 236 265 242" stroke="#6b3f26" '
                    'stroke-width="4" fill="none"/>')
    return r


def cachos():
    r = Retrato(33, '#7a4a32', '#b0935e', rosto_largura=1.02)
    cab = '#1d1512'
    r.terno('#2f3a36', camisa='#e8dfd0', gravata='#b7793e')
    # crachá
    r.corpo.append('<path d="M226 430 L300 500" stroke="#a9442f" '
                   'stroke-width="6"/>')
    r.corpo.append(poly([(312, 472), (352, 466), (356, 506), (316, 512)],
                        '#ece6da'))
    r.corpo.append(poly([(318, 480), (346, 476), (347, 484), (319, 488)],
                        '#a9442f'))
    r.corpo.append(poly([(320, 492), (340, 489), (341, 493), (321, 496)],
                        '#8a8178'))
    r.desenhar_rosto(blush=0.1)
    r.olhos(iris='#2a180f', olhar=-1)
    r.sobrancelhas('#150f0c', grossa=1.3, arqueada=1)
    r.boca('#6b3a2c', sorriso=2)
    # cachos curtos: volume com muitos aneis
    forma = [(178, 230), (168, 170), (182, 110), (226, 74), (290, 72),
             (334, 104), (346, 170), (334, 230), (326, 170), (300, 146),
             (256, 140), (210, 146), (188, 172)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=16, area=(166, 70, 346, 210))
    for _ in range(46):
        cx = r.r.uniform(172, 342)
        cy = r.r.uniform(76, 176)
        if cy > 150 and 200 < cx < 312:
            continue
        rad = r.r.uniform(7, 12)
        c = tom(cab, r.r.uniform(0.02, 0.18))
        a = r.r.uniform(0, 360)
        r.rosto.append(
            f'<path d="M{cx + rad} {cy} A{rad} {rad} 0 1 1 {cx} {cy - rad}" '
            f'stroke="{c}" stroke-width="2.2" fill="none" '
            f'transform="rotate({a:.0f} {cx:.0f} {cy:.0f})" '
            'stroke-linecap="round"/>')
    return r


def chanel():
    r = Retrato(44, '#e6bf9e', '#6f8193')
    cab = '#9a4a24'
    r.terno('#5a4a3e', camisa='#efe8dc', listrada='#a9442f')
    # cabelo de trás (chanel até o queixo)
    tras = [(158, 230), (166, 150), (200, 98), (256, 82), (314, 98),
            (348, 150), (356, 230), (352, 330), (330, 372), (300, 360),
            (212, 360), (182, 372), (160, 330)]
    r.atras.append(poly(tras, tom(cab, -0.08)))
    r.defs.append(f'<clipPath id="tras">{poly(tras, "#000")}</clipPath>')
    r.blocos(r.atras, 'tras', cab, n=20, area=(150, 200, 360, 380))
    r.desenhar_rosto(sardas=True, blush=0.22)
    r.olhos(iris='#5c6a3c', delineado=True, olhar=0)
    r.sobrancelhas('#7a3a1c', grossa=1.0, arqueada=4)
    r.boca('#b0584a', sorriso=0.5)
    # franja reta + laterais
    forma = [(160, 330), (162, 180), (188, 116), (240, 92), (300, 96),
             (340, 128), (352, 190), (350, 330), (330, 360), (322, 250),
             (316, 196), (300, 190), (212, 194), (196, 200), (192, 260),
             (186, 360)]
    r.rosto.append(poly(forma, cab))
    r.defs.append(f'<clipPath id="cab">{poly(forma, "#000")}</clipPath>')
    r.blocos(r.rosto, 'cab', cab, n=30, area=(156, 90, 356, 360))
    r.mechas(r.rosto, [(204, 104), (200, 140), (206, 170), (210, 196)], cab,
             n=14, dx=7.5, dy=-0.5, varia=0.12, largura=2)
    r.mechas(r.rosto, [(184, 130), (164, 200), (166, 290), (186, 364)], cab,
             n=6, dx=3.5, dy=0, varia=0.14)
    r.mechas(r.rosto, [(330, 130), (352, 200), (350, 290), (330, 364)], cab,
             n=6, dx=-3.5, dy=0, varia=0.14)
    r.mechas(r.rosto, [(176, 140), (150, 220), (150, 300), (172, 372)],
             tom(cab, 0.12), n=3, dx=-3, dy=0, largura=1.3, opac=0.7)
    r.mechas(r.rosto, [(338, 140), (364, 220), (364, 300), (342, 372)],
             tom(cab, 0.12), n=3, dx=3, dy=0, largura=1.3, opac=0.7)
    return r


def careca():
    r = Retrato(55, '#c99272', '#8e7a68', rosto_largura=1.05)
    barba = '#8f8a84'
    r.terno('#4a4438', camisa='#efe9de', borboleta='#9a3b2e')
    pele = '#c99272'
    X = r.x
    cranio = [(X(181), 205), (X(184), 150), (X(206), 108), (236, 90),
              (276, 90), (X(306), 108), (X(328), 150), (X(331), 205)]
    r.atras.append(poly(cranio, pele))
    r.atras.append(poly([(276, 90), (X(306), 108), (X(328), 150),
                         (X(331), 205), (296, 150)], tom(pele, -0.1)))
    r.atras.append(poly([(214, 112), (250, 94), (240, 124)],
                        tom(pele, 0.12)))
    r.desenhar_rosto(rugas=True, blush=0.1)
    # careca: brilho e cabelo grisalho nas laterais

    for lado in (-1, 1):
        x0 = 256 + lado * 76
        lat = [(x0, 176), (x0 + lado * 10, 196), (x0 + lado * 10, 244),
               (x0, 244), (x0 - lado * 4, 200)]
        r.rosto.append(poly(lat, barba))
        r.mechas(r.rosto, [(x0 - lado * 2, 180), (x0 + lado * 6, 200),
                           (x0 + lado * 8, 222), (x0 + lado * 4, 244)],
                 barba, n=4, dx=lado * 2, dy=0, largura=1.5, varia=0.15)
    # barba curta seguindo a mandíbula
    X = r.x
    barba_pts = [(X(186), 270), (X(196), 318), (X(210), 348), (X(228), 374),
                 (246, 390), (266, 390), (X(284), 374), (X(302), 348),
                 (X(316), 318), (X(326), 270), (X(318), 300), (300, 324),
                 (282, 330), (282, 318), (256, 310), (230, 318), (230, 330),
                 (212, 324), (X(194), 300)]
    r.rosto.append(poly(barba_pts, barba, 0.95))
    r.defs.append(f'<clipPath id="barba">{poly(barba_pts, "#000")}</clipPath>')
    r.blocos(r.rosto, 'barba', barba, n=24, area=(180, 270, 332, 392),
             tam=(8, 20))
    for _ in range(80):
        bx = r.r.uniform(186, 326)
        by = r.r.uniform(300, 390)
        r.rosto.append(
            f'<path d="M{bx:.0f} {by:.0f} l{r.r.uniform(-2, 2):.1f} 5" '
            f'stroke="{tom(barba, r.r.uniform(-0.2, 0.2))}" stroke-width="1.3" '
            'clip-path="url(#barba)"/>')
    r.olhos(iris='#4a3a2a', cansado=True)
    r.sobrancelhas('#9a948c', grossa=1.5, arqueada=0)
    r.boca('#a0685a', sorriso=1)
    # bigode
    r.rosto.append(poly([(226, 330), (246, 320), (256, 324), (266, 320),
                         (286, 330), (276, 336), (256, 330), (236, 336)],
                        tom(barba, -0.05)))
    # óculos de leitura meia-lua na ponta do nariz
    for cx in (r.x(224), r.x(288)):
        r.frente.append(f'<path d="M{cx - 24} 262 L{cx + 24} 262 Q{cx + 22} 284 '
                        f'{cx} 284 Q{cx - 22} 284 {cx - 24} 262" fill="#fff" '
                        'fill-opacity="0.1" stroke="#7a5a30" '
                        'stroke-width="3.5"/>')
    r.frente.append('<path d="M248 264 Q256 258 264 264" stroke="#7a5a30" '
                    'stroke-width="3.5" fill="none"/>')
    return r


TODOS = {'penteado': penteado, 'coque': coque, 'cachos': cachos,
         'chanel': chanel, 'careca': careca}

if __name__ == '__main__':
    destino = sys.argv[1]
    fundo = len(sys.argv) < 3 or sys.argv[2] != 'transparente'
    for nome, f in TODOS.items():
        with open(f'{destino}/estagiario-{nome}.svg', 'w') as arq:
            arq.write(f().svg(com_fundo=fundo))
