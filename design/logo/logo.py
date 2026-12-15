"""Logo do Digníssimo Estagiário em SVG, redesenhado a partir da imagem original (1024x1024).

O documento em forma de \"D\": contorno em cinco cores e três linhas. Medidas no espaço da imagem original.
"""
import math
import sys

W = 42  # espessura do traço
def arc_pt_y(cx, cy, r, y, side=1):
    return (cx + side*math.sqrt(r*r-(y-cy)**2), y)
L, T, B, Rx = 317, 260.5, 763.5, 707
rc = 40  # raio dos cantos à esquerda
tcx, tcy, tr = 520, 447.5, 187   # arco de cima à direita
bcx, bcy, br = 512, 568.5, 195   # arco de baixo à direita
c45 = (L+rc - rc*math.cos(math.pi/4), T+rc - rc*math.sin(math.pi/4))
p395 = arc_pt_y(tcx, tcy, tr, 400)
p600 = arc_pt_y(bcx, bcy, br, 600)
f = lambda p: f"{p[0]:.1f},{p[1]:.1f}"
CORES = dict(vinho="#701C39", oliva="#444C19", marinho="#1D375C", tijolo="#97331B",
             roxo="#532E7C", petroleo="#01545C", grafite="#363A45", verde="#184F32")
def corpo():
    s = f"fill='none' stroke-width='{W}' stroke-linejoin='round'"
    p = []
    p.append(f"<path d='M{f(c45)} A{rc},{rc} 0 0 1 {L+rc},{T} H{tcx} A{tr},{tr} 0 0 1 {f(p395)}' stroke='{CORES['vinho']}' {s}/>")
    p.append(f"<path d='M587,{T} V{374-22} A22,22 0 0 0 609,374 H{arc_pt_y(tcx,tcy,tr,374)[0]:.1f}' stroke='{CORES['vinho']}' {s}/>")
    p.append(f"<path d='M{f(c45)} A{rc},{rc} 0 0 0 {L},{T+rc} V600' stroke='{CORES['oliva']}' {s}/>")
    p.append(f"<path d='M{L},600 V{B-rc} A{rc},{rc} 0 0 0 {L+rc},{B} H512' stroke='{CORES['marinho']}' {s}/>")
    p.append(f"<path d='M512,{B} A{br},{br} 0 0 0 {f(p600)}' stroke='{CORES['tijolo']}' {s}/>")
    p.append(f"<path d='M{f(p600)} A{br},{br} 0 0 0 {Rx},{bcy} V{tcy} A{tr},{tr} 0 0 0 {f(p395)}' stroke='{CORES['roxo']}' {s}/>")
    for y, c in ((436, 'petroleo'), (528, 'grafite'), (620, 'verde')):
        p.append(f"<path d='M413,{y} H611' stroke='{CORES[c]}' stroke-width='{W}' stroke-linecap='round'/>")
    return "\n  ".join(p)
def svg(fundo=None, papel=None, margem=0.0, raio=0):
    # caixa do desenho: x 296..728, y 239..785 (546 de altura)
    cx, cy, h = 512, 512, 546
    lado = h * (1 + 2*margem)
    x0, y0 = cx - lado/2, cy - lado/2
    extra = []
    if fundo:
        extra.append(f"<rect x='{x0:.1f}' y='{y0:.1f}' width='{lado:.1f}' height='{lado:.1f}' rx='{raio*lado:.1f}' fill='{fundo}'/>")
    if papel:  # miolo do documento preenchido (para fundos escuros)
        extra.append(f"<path d='M{L},{T+rc} A{rc},{rc} 0 0 1 {L+rc},{T} H{tcx} A{tr},{tr} 0 0 1 {Rx},{tcy} V{bcy} A{br},{br} 0 0 1 512,{B} H{L+rc} A{rc},{rc} 0 0 1 {L},{B-rc} Z' fill='{papel}'/>")
    return (f"<svg xmlns='http://www.w3.org/2000/svg' viewBox='{x0:.1f} {y0:.1f} {lado:.1f} {lado:.1f}'>\n  "
            + "\n  ".join(extra) + ("\n  " if extra else "") + corpo() + "\n</svg>\n")
if __name__ == "__main__":
    import json
    print(svg(**json.loads(sys.argv[1]) if len(sys.argv) > 1 else {}))
