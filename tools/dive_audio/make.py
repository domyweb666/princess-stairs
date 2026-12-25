#!/usr/bin/env python3
"""吃塔怪的聲音，全部用算的，沒有用任何別人的音檔。紅白機那一套：方波、三角波、雜音。
用法：python3 tools/dive_audio/make.py [music|sfx|layers]（layers 只做連擊加速的疊層、風聲和配套的四個音效），輸出 assets/dive/audio/*.ogg。需要 numpy、soundfile。"""
import sys
from pathlib import Path
import numpy as np
import soundfile as sf

OUT = Path(__file__).resolve().parents[2] / "assets/dive/audio"
SR = 32000
RNG = np.random.default_rng(5)
NOTE = {n: i for i, n in enumerate(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"])}


def hz(name):
    return 440.0 * 2 ** ((NOTE[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


def env(n, a=0.004, d=0.0, s=1.0, r=0.02):
    """起音、衰減到 s、尾巴收掉"""
    t = np.arange(n) / SR
    e = np.minimum(1, t / max(a, 1e-4))
    if d > 0:
        e *= s + (1 - s) * np.exp(-t / d)
    k = min(n, int(r * SR))
    if k:
        e[-k:] *= np.linspace(1, 0, k)
    return e


def phase(freq, n):
    f = np.full(n, float(freq)) if np.isscalar(freq) else np.asarray(freq, float)[:n]
    return np.cumsum(f) / SR


def pulse(freq, n, duty=.5):
    p = phase(freq, n)
    out = np.zeros(n)
    f0 = freq if np.isscalar(freq) else float(np.mean(freq))
    top = max(1, min(24, int(SR * .45 / max(f0, 20))))       # 疊泛音，不會有刺耳的雜音
    for k in range(1, top + 1):
        out += np.sin(np.pi * k * duty) / k * np.cos(2 * np.pi * k * (p - duty / 2))
    return out * (4 / np.pi) * .5


def tri(freq, n):
    p = phase(freq, n) % 1
    return 4 * np.abs(p - .5) - 1


def sine(freq, n):
    return np.sin(2 * np.pi * phase(freq, n))


def low(x, a, b=None):
    """低通，頻率從 a 滑到 b"""
    n = len(x)
    f = np.full(n, a) if b is None else a * (b / a) ** (np.arange(n) / max(n, 1))
    k = 1 - np.exp(-2 * np.pi * f / SR)
    y = np.empty(n)
    s = 0.0
    for i in range(n):
        s += k[i] * (x[i] - s)
        y[i] = s
    return y


def high(x, f):
    return x - low(x, f)


def hiss(n):
    return RNG.uniform(-1, 1, n)


def sweep(a, b, n):
    return a * (b / a) ** (np.arange(n) / max(n, 1))


def mix(*parts):
    """[(波, 晚幾秒)] 疊起來"""
    n = max(int(at * SR) + len(w) for w, at in parts)
    out = np.zeros(n)
    for w, at in parts:
        i = int(at * SR)
        out[i:i + len(w)] += w
    return out


def S(sec):
    return int(sec * SR)


def crush(x, amount):
    return np.tanh(x * amount) / np.tanh(amount)


def save(name, x, peak):
    x = np.asarray(x, float)
    x = x / (np.abs(x).max() + 1e-9) * peak
    k = min(len(x), 32)
    x[:k] *= np.linspace(0, 1, k)
    for _ in range(4):          # 壓縮後的峰值會再高一點，太高就調小重存
        sf.write(OUT / f"{name}.ogg", x.astype(np.float32), SR, format="OGG", subtype="VORBIS")
        top = np.abs(sf.read(OUT / f"{name}.ogg")[0]).max()
        if top <= .92:
            break
        x *= .88 / top


# ---------- 音樂 ----------

class Song:
    def __init__(self, bpm, bars):
        self.step = 60 / bpm / 4                  # 十六分音符幾秒
        self.n = int(round(self.step * 16 * bars * SR))
        self.buf = np.zeros(self.n)

    def put(self, w, step):
        i = int(round(step * self.step * SR))
        j = np.arange(i, i + len(w)) % self.n     # 尾巴繞回開頭，接起來沒有縫
        np.add.at(self.buf, j, w)

    def line(self, text, voice, vol, start=0, octave=0, swing=0):
        """'D4:2 F4:2 -:4' 音名:幾個十六分音符，| 只是好看"""
        at = start
        for tok in text.split():
            if tok == "|":
                continue
            name, dur = tok.split(":")
            dur = float(dur)
            if name != "-":
                f = hz(name[:-1] + str(int(name[-1]) + octave))
                n = S(dur * self.step * voice.get("gate", .92))
                w = voice["wave"](f, n) * env(n, voice.get("a", .004), voice.get("d", 0), voice.get("s", 1), voice.get("r", .02))
                self.put(w * vol, at)
            at += dur
        return at

    def drums(self, rows, vol, bars, start=0):
        """每個鼓一行 16 格，x 大聲、o 小聲"""
        for kind, pat in rows.items():
            for bar in range(bars):
                one = pat[bar % len(pat)]
                for i, ch in enumerate(one):
                    if ch in "xo":
                        self.put(DRUM[kind] * vol * (1 if ch == "x" else .5), start + bar * 16 + i)


def vib(f, n):
    t = np.arange(n) / SR
    return f * (1 + .006 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - .12) * 6, 0, 1))


LEAD = dict(wave=lambda f, n: pulse(vib(f, n), n, .25), d=.35, s=.55, a=.004, r=.03, gate=.94)
SOFT = dict(wave=lambda f, n: pulse(f, n, .5) * .5 + tri(f, n) * .6, d=.3, s=.4, a=.01, r=.06, gate=1.0)
PLUCK = dict(wave=lambda f, n: pulse(f, n, .125), d=.07, s=.12, gate=.9)
BASS = dict(wave=lambda f, n: tri(f, n) * 1.0 + pulse(f, n, .5) * .22, d=.25, s=.75, gate=.88, r=.015)
GROWL = dict(wave=lambda f, n: crush(pulse(f, n, .5) + pulse(f * 1.006, n, .3), 1.6), d=.22, s=.6, gate=.82, r=.015)
BELL = dict(wave=lambda f, n: sine(f, n) + .5 * sine(f * 2.76, n) * np.exp(-np.arange(n) / SR * 14) + .25 * sine(f * 5.4, n) * np.exp(-np.arange(n) / SR * 30), d=.4, s=.0, gate=2.2, r=.1)

DRUM = {
    "k": sine(sweep(165, 42, S(.15)), S(.15)) * env(S(.15), .001, .08, 0, .03) * 1.25,
    "s": (low(high(hiss(S(.14)), 900), 7000) * env(S(.14), .001, .045, 0, .03) * 1.1 + tri(sweep(240, 150, S(.14)), S(.14)) * env(S(.14), .001, .04, 0) * .55),
    "h": high(hiss(S(.04)), 6000) * env(S(.04), .001, .012, 0, .01) * .55,
    "H": high(hiss(S(.16)), 5500) * env(S(.16), .001, .06, 0, .03) * .5,
    "t": sine(sweep(150, 78, S(.2)), S(.2)) * env(S(.2), .001, .09, 0, .03) * 1.1,
    "T": sine(sweep(105, 52, S(.26)), S(.26)) * env(S(.26), .001, .12, 0, .03) * 1.2,
    "c": high(hiss(S(.7)), 3500) * env(S(.7), .001, .25, 0, .1) * .7,
    "i": tri(2350, S(.03)) * env(S(.03), .0005, .008, 0, .005) * .8,      # 滴
    "a": tri(1760, S(.035)) * env(S(.035), .0005, .010, 0, .005) * .8,     # 答
}


def arp(chords, pattern, octave=5):
    """和弦拆開彈。chords 一小節一個，pattern 是第幾個音"""
    out = []
    for ch in chords:
        notes = ch.split(",")
        for i in pattern:
            nm = notes[i % len(notes)]
            out.append(f"{nm}{octave + i // len(notes)}:1")
    return " ".join(out)


def bassline(roots, rhythm):
    """rhythm 裡 1 根音、8 高八度、5 五度、. 接著上一個音、- 休息"""
    names = list(NOTE)
    out = []
    for r in roots:
        nm, oc = r[:-1], int(r[-1])
        for ch in rhythm:
            if ch == ".":
                a, d = out[-1].split(":")
                out[-1] = f"{a}:{int(d) + 1}"
            elif ch == "-":
                out.append("-:1")
            else:
                semi = NOTE[nm] + {"1": 0, "8": 12, "5": 7, "4": 5, "2": 1}[ch]
                out.append(f"{names[semi % 12]}{oc + semi // 12}:1")
    return " ".join(out)


def finish(name, song, vol):
    x = song.buf
    x = np.tanh(x * 1.15) / 1.15
    rms = np.sqrt(np.mean(x ** 2))
    x = x * (vol / rms)
    m = np.abs(x).max()
    if m > .93:
        x = np.tanh(x / m * 1.4) / np.tanh(1.4) * .93
    sf.write(OUT / f"{name}.ogg", x.astype(np.float32), SR, format="OGG", subtype="VORBIS")
    print(name, round(len(x) / SR, 1), "秒 peak", round(float(np.abs(x).max()), 2), "rms", round(float(np.sqrt(np.mean(x ** 2))), 3))


def music():
    # 標題：怪獸在上面睡覺的搖籃曲，A 小調
    s = Song(92, 8)
    s.line("E4:4 A4:4 C5:6 B4:2 | A4:4 E4:4 G4:8 | F4:4 A4:4 D5:6 C5:2 | B4:12 -:4 | "
           "E4:4 A4:4 C5:6 E5:2 | D5:4 C5:4 A4:8 | F4:4 G4:4 A4:4 B4:4 | A4:12 -:4", BELL, .30, octave=1)
    s.line(arp(["A,C,E", "C,E,G", "D,F,A", "E,G#,B", "A,C,E", "F,A,C", "D,F,A", "A,C,E"], [0, 1, 2, 3, 2, 1, 2, 3] * 2, 4), SOFT, .10)
    s.line(bassline(["A2", "C3", "D3", "E3", "A2", "F2", "D3", "A2"], "1.......5......."), BASS, .34)
    s.drums({"h": ["....o.......o..."]}, .3, 8)
    finish("title", s, .085)

    # 城堡：D 小調，一路往下跑
    bars = 16
    roots = ["D3", "D3", "A#2", "C3", "D3", "F3", "C3", "A2", "G2", "G2", "D3", "D3", "A#2", "C3", "A2", "A2"]
    ch = ["D,F,A", "D,F,A", "A#,D,F", "C,E,G", "D,F,A", "F,A,C", "C,E,G", "A,C#,E", "G,A#,D", "G,A#,D", "D,F,A", "D,F,A", "A#,D,F", "C,E,G", "A,C#,E", "A,C#,E"]
    s = Song(152, bars)
    s.line("D5:3 F5:3 A5:4 G5:2 F5:2 E5:2 | F5:3 D5:3 A4:6 -:4 | A#4:3 D5:3 F5:4 E5:2 D5:2 C5:2 | E5:3 C5:3 G4:6 -:4 | "
           "D5:3 F5:3 A5:4 A#5:2 A5:2 G5:2 | A5:3 F5:3 C5:6 F5:2 A5:2 | G5:3 E5:3 C5:4 D5:2 E5:2 G5:2 | E5:6 C#5:4 A4:4 -:2 | "
           "A#5:4 A5:2 G5:2 D5:4 G5:4 | A#5:3 A5:3 G5:4 F5:2 G5:4 | A5:4 G5:2 F5:2 D5:4 F5:4 | A5:3 G5:3 F5:4 E5:2 F5:4 | "
           "D5:3 F5:3 A#5:4 A5:2 F5:4 | E5:3 G5:3 C6:4 A#5:2 G5:4 | A5:3 G5:3 E5:4 C#5:3 E5:3 | A5:6 G5:2 F5:2 E5:2 C#5:4", LEAD, .22)
    s.line(arp(ch, [0, 1, 2, 3, 2, 1, 2, 3, 4, 3, 2, 3, 2, 1, 2, 1], 4), PLUCK, .13)
    s.line(bassline(roots, "1-181-181-185-81"), BASS, .40)
    s.drums({"k": ["x.....x.x.......", "x.....x.x.....x."], "s": ["....x.......x...", "....x.......x..o"], "h": ["x.o.x.o.x.o.x.o."], "c": ["x..............."] + ["................"] * 7}, .34, bars)
    finish("area0", s, .115)
    danger("danger0", 152, "D")

    # 鐘樓：G 小調，滴答滴答，跳著走
    roots = ["G2", "G2", "D#3", "F3", "G2", "A#2", "C3", "D3", "C3", "C3", "G2", "G2", "D#3", "F3", "D3", "D3"]
    ch = ["G,A#,D", "G,A#,D", "D#,G,A#", "F,A,C", "G,A#,D", "A#,D,F", "C,D#,G", "D,F#,A", "C,D#,G", "C,D#,G", "G,A#,D", "G,A#,D", "D#,G,A#", "F,A,C", "D,F#,A", "D,F#,A"]
    s = Song(160, 16)
    s.line("G5:1 -:1 G5:1 -:1 A#5:2 D6:2 -:2 C6:2 A#5:2 A5:2 | G5:2 -:2 D5:2 -:2 G5:4 -:4 | G5:1 -:1 G5:1 -:1 A#5:2 D#6:2 -:2 D6:2 C6:2 A#5:2 | A5:2 -:2 F5:2 -:2 A5:4 C6:4 | "
           "D6:1 -:1 D6:1 -:1 C6:2 A#5:2 -:2 A5:2 G5:2 F5:2 | D5:2 -:2 F5:2 -:2 A#5:4 -:4 | C6:2 A#5:2 G5:2 D#5:2 G5:2 A#5:2 C6:2 D#6:2 | D6:4 C6:2 A5:2 F#5:4 -:4 | "
           "D#6:2 -:2 D6:2 C6:2 G5:2 -:2 C6:4 | D#6:2 -:2 D6:2 C6:2 D6:2 D#6:2 G6:4 | D6:2 -:2 A#5:2 G5:2 D5:2 -:2 G5:4 | A#5:2 A5:2 G5:2 A5:2 A#5:2 C6:2 D6:4 | "
           "D#6:3 D6:3 A#5:2 G5:4 A#5:4 | C6:3 A5:3 F5:2 C6:4 D#6:4 | D6:2 F#5:2 A5:2 D6:2 C6:2 A5:2 F#5:2 A5:2 | D6:4 -:2 D6:2 C6:2 A#5:2 A5:2 F#5:2", dict(LEAD, wave=lambda f, n: pulse(vib(f, n), n, .5) * .8, d=.16, s=.4), .20)
    s.line(arp(ch, [0, 2, 1, 2, 3, 2, 1, 2, 0, 2, 1, 2, 4, 2, 3, 2], 4), PLUCK, .13)
    s.line(bassline(roots, "1.-.8.-.1.-.5.8."), BASS, .42)
    s.drums({"i": ["x.......x......."], "a": ["....x.......x..."], "k": ["x.......x..x....", "x.......x.x....."], "s": ["....x.......x...", "....x..o....x.o."], "h": ["o.x.o.x.o.x.o.x."]}, .34, 16)
    finish("area1", s, .115)
    danger("danger1", 160, "G")

    # 熔岩：E 弗里吉亞，低、重、急
    roots = ["E2", "E2", "F2", "E2", "E2", "G2", "F2", "D#2", "A2", "A2", "E2", "E2", "F2", "G2", "D#2", "E2"]
    ch = ["E,G,B", "E,G,B", "F,A,C", "E,G,B", "E,G,B", "G,B,D", "F,A,C", "D#,F#,B", "A,C,E", "A,C,E", "E,G,B", "E,G,B", "F,A,C", "G,B,D", "D#,F#,B", "E,G,B"]
    s = Song(168, 16)
    s.line("E5:2 E5:1 F5:1 E5:2 B4:2 E5:2 G5:2 F5:2 E5:2 | B5:6 A5:2 G5:4 E5:4 | F5:2 F5:1 G5:1 F5:2 C5:2 F5:2 A5:2 G5:2 F5:2 | E5:10 -:2 D5:2 D#5:2 | "
           "E5:2 E5:1 F5:1 E5:2 B4:2 E5:2 G5:2 B5:2 C6:2 | D6:6 B5:2 G5:4 B5:4 | C6:4 A5:2 F5:2 A5:4 C6:4 | B5:6 F#5:2 D#5:4 B4:4 | "
           "C6:3 B5:3 A5:2 E5:4 A5:4 | C6:3 D6:3 E6:2 C6:4 A5:4 | B5:3 A5:3 G5:2 E5:4 G5:4 | B5:3 C6:3 B5:2 G5:4 E5:4 | "
           "F5:2 A5:2 C6:2 F6:2 E6:2 C6:2 A5:2 F5:2 | G5:2 B5:2 D6:2 G6:2 F6:2 D6:2 B5:2 G5:2 | F#5:4 A5:2 B5:2 D#6:4 B5:4 | E6:8 -:2 E5:2 F5:2 D#5:2", LEAD, .20)
    s.line(arp(ch, [0, 1, 2, 1, 0, 1, 3, 1, 0, 1, 2, 1, 3, 2, 1, 2], 3), PLUCK, .15)
    s.line(bassline(roots, "1-111-118-111-51"), GROWL, .27)
    s.drums({"k": ["x..x..x.x..x..x.", "x..x..x.x.x.x.x."], "s": ["....x.......x...", "....x.......x.oo"], "h": ["x.x.x.x.x.x.x.x."], "T": ["..............o.", "................"], "c": ["x..............."] + ["................"] * 3}, .34, 16)
    finish("area2", s, .12)
    danger("danger2", 168, "E")

    # 首領：C 小調半音往上爬
    roots = ["C2", "C2", "C#2", "C2", "C2", "D#2", "D2", "G2", "G#2", "G2", "F2", "D#2", "D2", "D2", "G2", "G2"]
    ch = ["C,D#,G", "C,D#,G", "C#,F,G#", "C,D#,G", "C,D#,G", "D#,G,A#", "D,F,G#", "G,B,D", "G#,C,D#", "G,B,D", "F,G#,C", "D#,G,A#", "D,F,G#", "D,F,G#", "G,B,D", "G,B,F"]
    s = Song(178, 16)
    s.line("C5:2 D#5:1 C5:1 G5:4 F#5:2 F5:2 D#5:4 | C5:2 D#5:1 C5:1 C6:4 B5:2 A#5:2 G5:4 | C#6:3 C6:3 G#5:2 F5:4 G#5:4 | G5:6 D#5:2 C5:4 -:4 | "
           "C5:2 D#5:1 C5:1 G5:4 F#5:2 F5:2 D#5:4 | D#5:2 G5:2 A#5:2 D#6:2 D6:4 A#5:4 | D6:3 C6:3 G#5:2 F5:4 D5:4 | G5:3 B5:3 D6:2 F6:4 D6:4 | "
           "D#6:6 D6:2 C6:4 G#5:4 | D6:6 C6:2 B5:4 G5:4 | C6:6 A#5:2 G#5:4 F5:4 | A#5:6 G#5:2 G5:4 D#5:4 | "
           "F5:2 G#5:2 D6:2 C6:2 G#5:2 F5:2 D5:2 F5:2 | G#5:2 B5:2 D6:2 F6:2 D6:2 B5:2 G#5:2 F5:2 | G5:1 G5:1 -:2 G5:1 G5:1 -:2 B5:4 D6:4 | F6:4 D#6:2 D6:2 B5:2 G5:2 D5:2 B4:2", LEAD, .21)
    s.line(arp(ch, [0, 2, 1, 2] * 4, 4), PLUCK, .13)
    s.line(bassline(roots, "11-111-1118-1121"), GROWL, .28)
    s.drums({"k": ["x.x...x.x.x...x."], "s": ["....x.......x...", "....x..x....x.xx"], "h": ["x.x.x.x.x.x.x.x."], "t": ["................", "..........x.x..."], "c": ["x..............."] + ["................"] * 3}, .36, 16)
    finish("boss", s, .125)

    # 通關：C 大調，把標題的曲子變成大調
    s = Song(116, 8)
    s.line("E5:4 G5:4 C6:6 B5:2 | A5:4 G5:4 E5:8 | F5:4 A5:4 D6:6 C6:2 | B5:8 G5:8 | E5:4 G5:4 C6:6 E6:2 | D6:4 C6:4 A5:8 | F5:4 A5:4 G5:4 B5:4 | C6:14 -:2", LEAD, .2)
    s.line(arp(["C,E,G", "A,C,E", "D,F,A", "G,B,D", "C,E,G", "F,A,C", "G,B,D", "C,E,G"], [0, 1, 2, 3, 4, 3, 2, 1] * 2, 4), PLUCK, .15)
    s.line(bassline(["C3", "A2", "D3", "G2", "C3", "F2", "G2", "C3"], "1...5...8...5..."), BASS, .4)
    s.drums({"k": ["x.......x......."], "s": ["....o.......o..."], "h": ["o.o.o.o.o.o.o.o."], "c": ["x..............."] + ["................"] * 7}, .3, 8)
    finish("win", s, .11)


def danger(name, bpm, key):
    """怪獸靠近時疊上去的鼓和低音，跟那一區同速度，兩小節一圈，長度跟主曲一樣才不會跑掉"""
    s = Song(bpm, 16)
    s.drums({"T": ["x..x..x.x..x..x.", "x..x..x.x.x.x.xx"], "t": ["......o.......o.", "..o...o...o.o.oo"], "s": ["..............o.", "............o.oo"]}, .5, 16)
    s.line(bassline([key + "3"] * 16, "1-2-1-2-1-2-1-2-"), dict(GROWL, gate=.6), .16)
    finish(name, s, .11)


def rush(name, bpm, ch, bars=16):
    """連擊升檔時疊上去的：十六分音符的鈸、每拍的大鼓、往上爬的琶音。長度跟那一區的主曲一樣"""
    s = Song(bpm, bars)
    s.drums({"h": ["xoxoxoxoxoxoxoxo"], "k": ["x...x...x...x...", "x...x...x...x.x."], "s": ["....x..o....x..o", "....x..o....x.xx"], "H": ["..x...x...x...x."]}, .42, bars)
    s.line(arp(ch, [0, 1, 2, 3, 4, 5, 4, 3, 2, 3, 4, 5, 6, 5, 4, 3], 5), dict(PLUCK, d=.05, s=.05), .12)
    finish(name, s, .085)


def layers():
    """只重做這次加的幾層，不動主曲"""
    rush("rush0", 152, ["D,F,A", "D,F,A", "A#,D,F", "C,E,G", "D,F,A", "F,A,C", "C,E,G", "A,C#,E", "G,A#,D", "G,A#,D", "D,F,A", "D,F,A", "A#,D,F", "C,E,G", "A,C#,E", "A,C#,E"])
    rush("rush1", 160, ["G,A#,D", "G,A#,D", "D#,G,A#", "F,A,C", "G,A#,D", "A#,D,F", "C,D#,G", "D,F#,A", "C,D#,G", "C,D#,G", "G,A#,D", "G,A#,D", "D#,G,A#", "F,A,C", "D,F#,A", "D,F#,A"])
    rush("rush2", 168, ["E,G,B", "E,G,B", "F,A,C", "E,G,B", "E,G,B", "G,B,D", "F,A,C", "D#,F#,B", "A,C,E", "A,C,E", "E,G,B", "E,G,B", "F,A,C", "G,B,D", "D#,F#,B", "E,G,B"])
    rush("rush3", 178, ["C,D#,G", "C,D#,G", "C#,F,G#", "C,D#,G", "C,D#,G", "D#,G,A#", "D,F,G#", "G,B,D", "G#,C,D#", "G,B,D", "F,G#,C", "D#,G,A#", "D,F,G#", "D,F,G#", "G,B,D", "G,B,F"])
    n = S(3.0)                  # 風：兩段雜音頭尾接起來，聽不出接縫
    x = hiss(n + S(.5))
    x = high(low(low(x, 1500), 1900), 260)
    k = S(.5)
    x[:k] = x[:k] * np.linspace(0, 1, k) + x[n:n + k] * np.linspace(1, 0, k)
    x = x[:n]
    x *= .8 + .2 * np.sin(2 * np.pi * np.arange(n) / SR * (4 / 3.0))
    x = x / np.sqrt(np.mean(x ** 2)) * .09
    sf.write(OUT / "wind.ogg", x.astype(np.float32), SR, format="OGG", subtype="VORBIS")


# ---------- 音效 ----------

def sfx(only=()):
    def noise(a, b, sec, d=None, hp=0):
        n = S(sec)
        x = low(hiss(n), a, b)
        if hp:
            x = high(x, hp)
        x /= np.abs(x).max() + 1e-9
        return x * env(n, .001, d or sec / 3, 0, .01)

    def zip_(wave, a, b, sec, d=None, duty=.5):
        n = S(sec)
        w = pulse(sweep(a, b, n), n, duty) if wave == "p" else (tri if wave == "t" else sine)(sweep(a, b, n), n)
        return w * env(n, .001, d or sec / 2.5, 0, .01)

    def tune(notes, each, vol=1, wave="p", tail=.12, duty=.25):
        parts = []
        for i, nm in enumerate(notes):
            n = S(each + tail)
            w = pulse(hz(nm), n, duty) if wave == "p" else tri(hz(nm), n)
            parts.append((w * env(n, .002, (each + tail) / 2.5, 0, .02) * vol, i * each))
        return mix(*parts)

    P = {}
    P["shot_gun"] = (mix((noise(6000, 700, .08), 0), (zip_("p", 620, 120, .07) * .7, 0), (zip_("s", 190, 70, .06) * .6, 0)), .50)
    P["shot_burst"] = (mix((noise(7000, 900, .06), 0), (zip_("p", 760, 180, .05) * .7, 0)), .46)
    P["shot_swing"] = (mix((noise(8000, 1500, .05), 0), (zip_("p", 900, 260, .05, duty=.25) * .8, 0)), .42)
    P["shot_scatter"] = (mix((noise(4200, 180, .22, .07), 0), (zip_("s", 210, 44, .2) * 1.2, 0), (zip_("p", 420, 60, .1) * .5, 0)), .74)
    P["shot_laser"] = (mix((zip_("p", 1900, 240, .24, .12, .25), 0), (zip_("p", 1910, 250, .24, .12) * .6, 0), (zip_("s", 260, 50, .2) * .9, 0), (noise(9000, 2000, .1) * .4, 0)), .62)
    P["shot_bomb"] = (mix((zip_("s", 340, 90, .16) * 1.1, 0), (noise(1400, 300, .09) * .7, 0)), .66)
    P["shot_boom"] = (mix(*[(zip_("t", 900 - i * 90, 500, .05), i * .045) for i in range(4)], (noise(5000, 1500, .06) * .5, 0)), .5)
    P["shot_flame"] = (noise(2600, 500, .13, .06), .34)
    P["last"] = (mix((zip_("p", 1300, 2600, .08, duty=.25), 0), (noise(3000, 200, .15) * .6, .02)), .4)
    P["empty"] = (mix((zip_("p", 210, 170, .03) * .8, 0), (zip_("p", 170, 150, .03) * .6, .05)), .3)
    P["jump"] = (zip_("p", 260, 640, .11, .08, .25), .32)
    P["airstep"] = (mix((zip_("p", 420, 1300, .13, .08, .25), 0), (noise(7000, 2500, .1) * .3, 0)), .4)
    P["land"] = (mix((zip_("s", 150, 55, .09) * 1.2, 0), (noise(1000, 250, .06) * .5, 0)), .46)
    P["spring"] = (mix((zip_("t", 200, 980, .24, .16), 0), (zip_("p", 200, 980, .2, .1, .125) * .3, 0)), .55)
    P["graze"] = (zip_("t", 900, 1600, .1), .42)
    P["hit"] = (mix((noise(3600, 900, .05), 0), (zip_("p", 260, 150, .05) * .6, 0)), .42)
    P["clang"] = (mix((sine(1870, S(.16)) * env(S(.16), .001, .05, 0), 0), (sine(2790, S(.12)) * env(S(.12), .001, .03, 0) * .7, 0), (sine(4150, S(.06)) * env(S(.06), .001, .015, 0) * .5, 0)), .38)
    P["break"] = (mix((noise(2600, 260, .13), 0), (zip_("s", 170, 60, .1) * .9, 0), (noise(4000, 1500, .05) * .5, .05)), .52)
    P["loosen"] = (mix(*[(noise(1800, 600, .035) * .8, i * .05) for i in range(3)]), .32)
    P["kill"] = (mix((noise(4200, 420, .11), 0), (zip_("p", 330, 338, .12, .06, .25) * .9, 0), (zip_("s", 200, 60, .08) * .7, 0)), .55)
    P["stomp"] = (mix((zip_("s", 250, 48, .16) * 1.4, 0), (noise(2400, 220, .08) * .7, 0), (zip_("p", 330, 500, .14, .07, .25) * .75, .012)), .72)
    P["zap"] = (mix(*[(zip_("p", 1500 + 700 * (i % 2), 700, .03, duty=.125), i * .025) for i in range(5)]), .4)
    P["blast"] = (mix((crush(noise(2800, 70, .5, .16), 2), 0), (zip_("s", 140, 30, .4, .2) * 1.2, 0)), .85)
    P["balloon"] = (mix((noise(9000, 2600, .05), 0), (zip_("s", 700, 180, .06) * .9, 0)), .5)
    P["lit"] = (mix((zip_("p", 500, 760, .06, duty=.25), 0), (noise(9000, 6000, .3, .15, 3000) * .6, .04)), .42)
    P["coin"] = (mix((zip_("p", 1319, 1319, .035, duty=.25), 0), (zip_("p", 1760, 1760, .09, .04, .25), .032)), .22)
    P["heal"] = (tune(["C5", "E5", "G5", "C6"], .06, wave="t"), .55)
    P["pay_0"] = (tune(["E5", "G5"], .05), .3)
    P["pay_1"] = (tune(["C5", "E5", "G5", "C6"], .05), .4)
    P["pay_2"] = (tune(["C5", "E5", "G5", "C6", "E6", "G6"], .05), .48)
    P["pay_3"] = (mix((tune(["C5", "E5", "G5", "C6", "E6", "G6", "C7", "E7"], .05), 0), (tune(["C4", "G4", "C5", "G5"], .1, .7, "t"), 0)), .56)
    for i, (a, b) in enumerate([(440, 880), (550, 1100), (660, 1320)]):
        P[f"tier_{i + 1}"] = (mix((zip_("p", a / 2, a, .22, .16, .5) * .7, 0), (zip_("p", b, b, .2, .1, .25), .09), (noise(6000, 9000, .2, .1, 2500) * .3, 0)), .46 + i * .05)
    P["hurt"] = (mix((crush(zip_("p", 420, 60, .32, .16), 2), 0), (noise(2000, 120, .26), 0), (zip_("s", 120, 40, .3) * 1.0, 0)), .82)
    P["dead"] = (mix((zip_("p", 460, 40, .95, .5), .02), (zip_("t", 300, 30, .95, .5), .02), (noise(1500, 60, .7) * .8, 0), (tune(["A4", "F4", "D4", "A3"], .15, .5, "p", .2, .5), .1)), .75)
    P["danger"] = (mix((zip_("s", 86, 46, .12, .05), 0), (zip_("s", 76, 42, .12, .05) * .7, .13)), .62)
    P["step"] = (mix((zip_("s", 92, 38, .14, .06), 0), (noise(500, 120, .1) * .8, 0)), .42)
    n = S(.95)
    t = np.arange(n) / SR
    growl = crush(pulse(sweep(120, 52, n) * (1 + .09 * np.sin(2 * np.pi * 23 * t)), n, .5) + pulse(sweep(181, 77, n) * (1 + .07 * np.sin(2 * np.pi * 31 * t)), n, .3) * .8 + low(hiss(n), 1400, 300) * 2.2, 1.8)
    P["roar"] = (low(growl, 2600, 700) * env(n, .05, .45, .0, .2), .9)
    n = S(.62)
    t = np.arange(n) / SR
    P["tell_lunge"] = (low(crush(pulse(sweep(58, 128, n) * (1 + .1 * np.sin(2 * np.pi * 26 * t)), n, .5) + low(hiss(n), 700, 1700) * 1.6, 1.8), 900, 2600) * np.linspace(.25, 1, n) * env(n, .02, 0, 1, .03), .7)
    P["tell_tongue"] = (mix(*[(zip_("s", 700 - 40 * (i % 3), 1250, .05), i * .11) for i in range(6)]), .5)
    P["tell_spit"] = (mix(*[(zip_("t", 130 + i * 22, 170 + i * 30, .1), i * .1) for i in range(6)], (low(hiss(S(.6)), 500, 1100) * np.linspace(0, .7, S(.6)), 0)), .56)
    P["tell_inhale"] = (low(hiss(S(.5)), 400, 2600) * np.linspace(0, 1, S(.5)), .5)
    P["lunge"] = (mix((noise(1500, 160, .3) * .9, 0), (zip_("s", 180, 40, .3) * 1.1, 0)), .72)
    P["bite"] = (mix((noise(5000, 500, .07) * 1.1, 0), (sine(1400, S(.05)) * env(S(.05), .001, .02, 0), 0), (zip_("s", 230, 40, .22) * 1.3, 0), (noise(3000, 400, .06) * .7, .09)), .9)
    P["lick"] = (mix((zip_("t", 240, 900, .1), 0), (noise(2200, 5000, .1) * .5, 0), (zip_("t", 900, 260, .12) * .7, .16)), .6)
    P["spit"] = (mix((noise(1700, 200, .22) * .9, 0), (zip_("s", 260, 70, .2), 0)), .68)
    n = S(1.7)
    P["inhale"] = (low(hiss(n), 1100, 2400) * (.6 + .4 * np.sin(2 * np.pi * 6 * np.arange(n) / SR)) * env(n, .2, 0, 1, .4), .42)
    P["eat"] = (mix((noise(1300, 300, .05), 0), (noise(1100, 260, .05) * .9, .08), (zip_("s", 150, 80, .1) * .6, 0)), .4)
    P["swallow"] = (mix((zip_("s", 420, 90, .14) * .8, 0), (crush(noise(1700, 60, .6, .2), 2.2), .1), (zip_("s", 120, 28, .55, .25) * 1.3, .1), (tune(["E6", "C6", "A5", "F5"], .08, .3), .3)), .9)
    P["dodge"] = (mix((noise(9000, 2500, .12, .05, 1500) * .7, 0), (tune(["G5", "D6"], .05, .8), .03)), .4)
    P["cannon"] = (mix((noise(1600, 160, .15), 0), (zip_("s", 260, 60, .13) * 1.1, 0)), .45)
    P["cuckoo"] = (mix((zip_("t", 988, 960, .13, .3) + zip_("s", 988, 960, .13, .3), 0), (zip_("t", 784, 770, .2, .3) + zip_("s", 784, 770, .2, .3), .17)), .5)
    P["ember"] = (noise(1200, 4200, .22, .12), .3)
    P["pillar"] = (mix((crush(noise(3200, 260, .6, .3), 1.6), 0), (zip_("s", 90, 38, .5, .3), 0)), .7)
    P["cards"] = (tune(["D5", "A5", "D6"], .08, 1, "t", .3), .5)
    P["pick"] = (tune(["C5", "G5", "C6", "E6"], .05), .42)
    P["gate"] = (mix((noise(900, 90, .3) * 1.1, 0), (sine(330, S(.4)) * env(S(.4), .001, .12, 0) * .5, 0), (sine(497, S(.35)) * env(S(.35), .001, .09, 0) * .4, 0), (zip_("s", 110, 36, .3), 0), (tune(["D5", "F5", "A5", "D6"], .09, .5), .25)), .8)
    P["bang"] = (mix((noise(500, 80, .2), 0), (sine(247, S(.3)) * env(S(.3), .001, .1, 0) * .4, 0), (sine(371, S(.25)) * env(S(.25), .001, .07, 0) * .3, 0), (zip_("s", 95, 38, .2), 0)), .42)
    P["stage"] = (tune(["A4", "D5", "F5", "A5"], .07), .42)
    P["bubble"] = (mix((zip_("s", 300, 900, .16, .1), 0), (zip_("s", 500, 1300, .14, .1) * .5, .06)), .42)
    P["unbubble"] = (zip_("s", 900, 300, .14, .09), .36)
    P["take"] = (tune(["G5", "B5", "D6", "G6"], .045, 1, "p", .14), .44)
    P["deny"] = (tune(["D4", "C#4"], .09, 1, "p", .06, .5), .34)
    P["dive"] = (mix((zip_("s", 520, 50, 1.0, .7), 0), (noise(2400, 200, 1.0, .5) * .5, 0), (crush(noise(800, 60, .4), 2), .95)), .8)
    P["mouth"] = (mix((zip_("t", 90, 210, .16), 0), (noise(700, 1600, .14) * .7, 0)), .5)
    P["eye"] = (mix((zip_("s", 900, 120, .2, .1) * 1.0, 0), (noise(4000, 300, .12), 0), (zip_("p", 700, 1100, .1, duty=.25) * .6, .02)), .8)
    P["boss_dead"] = (mix((crush(noise(2600, 50, 1.6, .7), 2.2), 0), (zip_("s", 150, 24, 1.4, .8) * 1.2, 0), *[(noise(3000, 200, .2) * .8, .25 + i * .22) for i in range(5)]), .95)
    P["unlock"] = (mix((tune(["C5", "E5", "G5", "C6", "G5", "C6", "E6"], .075), 0), (tune(["C4", "C4", "G4", "C5"], .13, .7, "t"), 0)), .5)
    P["tap"] = (mix((zip_("p", 700, 880, .04, duty=.25), 0)), .26)
    P["tick"] = (zip_("p", 520, 540, .025, duty=.25), .22)
    P["pound"] = (mix((noise(3000, 200, .14), 0), (zip_("s", 210, 44, .16) * 1.4, 0), (noise(5000, 1200, .05) * .6, .04)), .62)
    P["close"] = (mix((noise(1200, 9000, .3, .2, 700) * .9, 0), (sine(1500, S(.05)) * env(S(.05), .001, .02, 0) * 1.1, 0), (zip_("s", 300, 60, .16) * 1.1, 0), (tune(["D5", "A5", "D6", "A6"], .035, .8), .05)), .82)
    P["rush"] = (mix((crush(noise(500, 7000, .5, .3), 1.8), 0), (zip_("p", 160, 1500, .42, .3, .25) * .7, 0), (zip_("s", 200, 36, .5, .3) * 1.3, .1), (tune(["D5", "A5", "D6", "F6", "A6"], .05, .8), .16)), .92)
    P["rush_over"] = (mix((zip_("p", 900, 180, .3, .2, .25) * .6, 0), (noise(4000, 300, .3, .15) * .5, 0)), .4)
    for k, (w, peak) in P.items():
        if only and k not in only:
            continue
        save("s_" + k, w, peak)
    print(len(P), "個音效")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    what = sys.argv[1:] or ["music", "sfx"]
    if "music" in what:
        music()
    if "music" in what or "layers" in what:
        layers()
    if "layers" in what:
        sfx(["pound", "close", "rush", "rush_over"])
    if "sfx" in what:
        sfx()
