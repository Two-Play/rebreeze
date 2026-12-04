#!/usr/bin/env python3
"""Erzeugt die Sound-Themes „Anthrazit“ (glas), „Anthrazit Tiefe“ (tiefe) und
„Anthrazit Aura“ (aura).

glas:  kurze, weiche, gläserne Klänge, heller kleiner Raum.
tiefe: moderner und voluminöser – eine Oktave tiefer, warmer Mallet-Anschlag
       (FM, klingt wie Holz/Stein und wird dann zum reinen Ton), weicher
       Sub-Bass mit leichtem Abwärts-Gleiten, ein Hauch Atem-Rauschen, breiter
       Chorus und ein großer, dunkler Raum.
aura:  im Stil moderner Windows-11-Systemklänge (eigene Melodien, nichts
       nachgebaut): weicher FM-E-Piano-/Kalimba-Ton, eigene Melodien in
       As-Dur-lydisch mit offenen Akkorden (None, Septime), oft zwei Töne
       zugleich. Anmelden: ein aufsteigender Luftzug, dann ein aufgefächerter
       Akkord über einer anschwellenden Fläche. Weicher, mittelgroßer Raum.

Alle Klänge werden hier synthetisiert (keine fremden Aufnahmen): Sinus-Teiltöne
mit weichem Anschlag und Abklingen, leichte Stereobreite, etwas Hall. Tonart
D-Dur-pentatonisch, damit alle Klänge zueinander passen. Häufige Klänge
(Lautstärke, Glocke, Knöpfe) sind bewusst leise und kurz.

Ausführen (macht install.sh, braucht numpy und ffmpeg):
    python3 tools/gen-sounds.py --out ~/.local/share/sounds/Anthrazit
    python3 tools/gen-sounds.py --variant tiefe --out ~/.local/share/sounds/AnthrazitTiefe
    python3 tools/gen-sounds.py --variant aura --out ~/.local/share/sounds/AnthrazitAura
"""
import argparse
import shutil
import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

SR = 48000
RNG = np.random.default_rng(7)      # fester Startwert: jedes Mal gleiche Klänge

VARIANTS = {
    "glas":  {"name": "Anthrazit", "comment": "Weiche, gläserne Klänge passend zu Anthrazit",
              "room": 1.0, "ir_len": 1.1, "ir_decay": 5.5, "ir_smooth": 6, "tail": 0.002},
    "tiefe": {"name": "Anthrazit Tiefe",
              "comment": "Moderne, voluminöse Klänge mit warmem Bass passend zu Anthrazit",
              # weniger Hall als zuerst (war 1,9 / 2,4 s / 2,6): Raum klein, aber warm
              "room": 1.05, "ir_len": 1.3, "ir_decay": 4.5, "ir_smooth": 12, "tail": 0.012},
    "aura":  {"name": "Anthrazit Aura",
              "comment": "Runde, luftige Klänge im Stil moderner Systemklänge passend zu Anthrazit",
              "room": 1.25, "ir_len": 1.5, "ir_decay": 3.8, "ir_smooth": 9, "tail": 0.006},
}
STYLE = VARIANTS["glas"]


# ---- Bausteine ---------------------------------------------------------------

def note(name):
    """Notenname (z. B. 'A5', 'F#6') -> Frequenz in Hz."""
    names = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6,
             "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11,
             "Db": 1, "Eb": 3, "Gb": 6, "Ab": 8, "Bb": 10}
    pitch, octave = name[:-1], int(name[-1])
    midi = 12 * (octave + 1) + names[pitch]
    return 440.0 * 2 ** ((midi - 69) / 12)


def silence(sec):
    return np.zeros((int(sec * SR), 2))


def glass(freq, dur=0.9, amp=1.0, decay=5.0, attack=0.004, bright=1.0, pan=0.0):
    """Ton der aktiven Variante (alle Klänge rufen nur diese Funktion auf)."""
    if STYLE is VARIANTS["tiefe"]:
        return deep(freq, dur, amp, decay, bright, pan)
    if STYLE is VARIANTS["aura"]:
        return tine(freq, dur, amp, decay, bright, pan)
    return glass_tone(freq, dur, amp, decay, attack, bright, pan)


def glass_tone(freq, dur=0.9, amp=1.0, decay=5.0, attack=0.004, bright=1.0, pan=0.0):
    """Gläserner Ton: Grundton plus leicht unharmonische Obertöne, die schneller
    verklingen als der Grundton."""
    t = np.arange(int(dur * SR)) / SR
    partials = [(1.0, 1.0, 1.0), (2.0, 0.32 * bright, 1.8),
                (3.01, 0.12 * bright, 2.8), (4.17, 0.05 * bright, 4.0)]
    out = np.zeros((len(t), 2))
    for ratio, a, dk in partials:
        f = freq * ratio
        if f > SR * 0.45:
            continue
        for ch, detune in ((0, -0.6), (1, 0.6)):           # Schwebung = Breite
            phase = RNG.uniform(0, 2 * np.pi)
            out[:, ch] += a * np.sin(2 * np.pi * (f + detune) * t + phase) * np.exp(-decay * dk * t)
    env = np.minimum(1.0, t / attack)
    fade = np.minimum(1.0, (dur - t) / 0.02)                # kein Knacken am Ende
    out *= (env * fade)[:, None] * amp
    return panned(out, pan)


def deep(freq, dur, amp, decay, bright, pan):
    """Tiefe: Mallet-Körper eine Oktave tiefer, Sub-Bass, Atem, Chorus."""
    f = freq / 2
    dur = dur * 1.1 + 0.08                  # knapp, der Bass trägt den Ausklang
    decay = decay * 0.9
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros((n, 2))

    # Körper: FM-Mallet. Der Modulationsindex fällt schnell ab – der Anschlag
    # klingt holzig/natürlich, danach bleibt ein runder, reiner Ton.
    # Dynamik: kräftiger Anschlag, der schnell auf einen leiseren, kurzen
    # Ausklang fällt (zweistufige Hüllkurve) – so wirkt der Ton „gespielt“.
    index = (2.6 + 1.0 * bright) * np.exp(-t * 45)
    body_env = np.minimum(1, t / 0.003) * (0.62 * np.exp(-decay * 3.2 * t) + 0.38 * np.exp(-decay * t))
    for ch, cents, delay in ((0, -4, 0.0), (1, 4, 0.0006)):   # Chorus + Breite
        fc = f * 2 ** (cents / 1200)
        tt = np.maximum(0, t - delay)
        mod = index * np.sin(2 * np.pi * fc * 1.0 * tt)
        out[:, ch] += np.sin(2 * np.pi * fc * tt + mod) * body_env
        # schwebender Oberton für den „futuristischen“ Glanz, setzt weich ein
        shimmer_env = (1 - np.exp(-t * 18)) * np.exp(-decay * 1.6 * t) * 0.16 * bright
        out[:, ch] += np.sin(2 * np.pi * fc * 2.005 * tt + ch) * shimmer_env

    # Sub-Bass: gleiche Tonklasse im Bereich 55–110 Hz, gleitet sanft von oben ein
    sub = f
    while sub > 110:
        sub /= 2
    glide = 1 + 0.14 * np.exp(-t * 55)      # kurzer Punch von oben
    phase = 2 * np.pi * np.cumsum(sub * glide) / SR
    sub_env = np.minimum(1, t / 0.005) * (0.6 * np.exp(-t * 22) + 0.4 * np.exp(-decay * 1.2 * t))
    s = np.sin(phase) * sub_env * 0.6
    out += s[:, None]

    # Atem: kurzer, gefilterter Rauschhauch beim Anschlag
    breath_n = min(n, int(0.08 * SR))
    if breath_n > 64:
        b = swoosh(breath_n / SR, f * 3, f * 1.5, 0.05, 0.7)
        out[:breath_n] += b
    # Anschlagsgeräusch: kurzer, gefilterter Klick (~2 kHz) für Präsenz
    click = swoosh(0.012, 2600, 1600, 0.10, 0.5)
    out[:len(click)] += click * np.exp(-np.arange(len(click)) / SR * 400)[:, None]

    fade = np.minimum(1.0, (dur - t) / 0.06)
    out *= fade[:, None] * amp
    return panned(out, pan)


def tine(freq, dur, amp, decay, bright, pan):
    """Aura: weicher E-Piano-/Kalimba-Ton (FM).

    Ein Modulator in gleicher Höhe gibt beim Anschlag einen hellen, glockigen
    Kern, der in wenigen Millisekunden zu einem fast reinen Sinus wird. Eine
    leise Oktave darüber gibt Glanz, eine zweite, um 6 Cent verstimmte Stimme
    auf der anderen Seite gibt Breite.
    """
    dur = dur + 0.1
    n = int(dur * SR)
    t = np.arange(n) / SR
    env = np.minimum(1, t / 0.003) * (0.6 * np.exp(-decay * 1.5 * t) + 0.4 * np.exp(-decay * 0.5 * t))
    index = bright * (0.3 + 1.6 * np.exp(-t * 26))
    out = np.zeros((n, 2))
    for ch, cents in ((0, -3.0), (1, 3.0)):
        f = freq * 2 ** (cents / 1200)
        mod = index * np.sin(2 * np.pi * f * t)
        sig = np.sin(2 * np.pi * f * t + mod)
        sig += 0.16 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * decay * 2)
        sig += 0.12 * np.sin(np.pi * f * t) * np.exp(-t * decay)              # Wärme
        sig += 0.07 * bright * np.sin(2 * np.pi * 2.76 * f * t) * np.exp(-t * decay * 4)  # Glockenspiel
        out[:, ch] = sig * env
    fade = np.minimum(1.0, (dur - t) / 0.05)
    out *= fade[:, None] * amp
    return panned(out, pan)


def airpad(freqs, dur, amp=1.0, swell=0.35):
    """Aura: luftige Fläche, die langsam anschwillt und ausatmet.

    Jeder Akkordton aus zwei leicht verstimmten Sinus-/Dreieck-Stimmen mit
    langsamem Schweben, dazu ein Band aus weichem Rauschen („Luft“).
    """
    n = int(dur * SR)
    t = np.arange(n) / SR
    env = (1 - np.exp(-t / swell * 3)) * np.minimum(1, (dur - t) / (dur * 0.55)) ** 2
    out = np.zeros((n, 2))
    for i, f in enumerate(freqs):
        for ch, cents in ((0, -5.0), (1, 5.0)):
            fv = f * 2 ** (cents / 1200)
            vib = 1 + 0.0012 * np.sin(2 * np.pi * (0.35 + 0.1 * i) * t + ch)
            phase = 2 * np.pi * np.cumsum(fv * vib) / SR + RNG.uniform(0, 2 * np.pi)
            w = np.sin(phase) + 0.08 * np.sin(3 * phase)
            out[:, ch] += w / len(freqs)
    air = swoosh(dur, 2500, 6000, 1.0, 0.7) * 0.05
    out += air[:n]
    return out * env[:, None] * amp


def thump(freq=70, dur=0.12, amp=1.0):
    """Weicher, tiefer Puls (Tiefe-Variante unter Klicks)."""
    t = np.arange(int(dur * SR)) / SR
    phase = 2 * np.pi * np.cumsum(freq * (1 + 0.6 * np.exp(-t * 60))) / SR
    env = np.minimum(1, t / 0.003) * np.exp(-t * 32)
    x = np.sin(phase) * env * amp
    return np.stack([x, x], axis=1)


def tick(freq=1800, dur=0.05, amp=1.0, pan=0.0):
    """Sehr kurzer, weicher Klick (Lautstärke, Knöpfe)."""
    if STYLE is VARIANTS["aura"]:
        # winziger, weicher Tupfer
        return tine(note("Eb6") if freq < 2000 else note("Bb6"), 0.04, amp, 34, 0.5, pan)
    if STYLE is VARIANTS["tiefe"]:
        click = tick_raw(freq * 0.6, dur * 1.2, 0.45, pan)
        return seq((0, click), (0, thump(85, 0.11, 1.0)))
    return tick_raw(freq, dur, amp, pan)


def tick_raw(freq, dur, amp=1.0, pan=0.0):
    t = np.arange(int(dur * SR)) / SR
    env = np.minimum(1.0, t / 0.0015) * np.exp(-t * 90)
    sig = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(2 * np.pi * freq * 2.03 * t) * np.exp(-t * 60)
    out = np.stack([sig, sig], axis=1) * env[:, None] * amp
    return panned(out, pan)


def swoosh(dur=0.35, f_from=600, f_to=4200, amp=1.0, width=0.5):
    """Gefiltertes Rauschen mit wanderndem Bandpass (Senden, Papierkorb)."""
    n = int(dur * SR)
    frame, hop = 1024, 256
    window = np.hanning(frame)
    freqs = np.fft.rfftfreq(frame, 1 / SR)
    out = np.zeros((n + frame, 2))
    for ch in range(2):
        noise = RNG.standard_normal(n + frame)
        for start in range(0, n, hop):
            p = start / n
            fc = f_from * (f_to / f_from) ** p                # logarithmisch wandern
            mask = np.exp(-0.5 * (np.log(np.maximum(freqs, 1) / fc) / width) ** 2)
            spec = np.fft.rfft(noise[start:start + frame] * window) * mask
            out[start:start + frame, ch] += np.fft.irfft(spec) * window
    out = out[:n]
    t = np.arange(n) / SR
    env = np.sin(np.pi * np.minimum(1, t / dur)) ** 1.5      # an- und abschwellen
    out *= env[:, None]
    return out / (np.abs(out).max() + 1e-9) * amp


def panned(x, pan):
    if pan:
        x = x.copy()
        x[:, 0] *= 1 - max(0, pan)
        x[:, 1] *= 1 + min(0, pan)
    return x


def seq(*parts):
    """[(Startzeit, Klang), …] übereinanderlegen."""
    end = max(int(s * SR) + len(x) for s, x in parts)
    out = np.zeros((end, 2))
    for k, (s, x) in enumerate(parts):
        i = int(s * SR)
        v = 1.0
        if STYLE is not VARIANTS["glas"] and len(parts) > 1:
            # Phrasierung: zum letzten Ton hin lauter werden, leicht lebendig variiert
            v = (0.62 + 0.38 * k / (len(parts) - 1)) * RNG.uniform(0.93, 1.05)
        out[i:i + len(x)] += x * v
    return out


_IR = None


def reverb(x, mix=0.16):
    """Raum der Variante: Faltung mit abklingendem, gefiltertem Rauschen
    (glas: klein und hell, tiefe: groß und dunkel)."""
    global _IR
    if _IR is None:
        n = int(STYLE["ir_len"] * SR)
        t = np.arange(n) / SR
        ir = RNG.standard_normal((n, 2)) * np.exp(-t * STYLE["ir_decay"])[:, None]
        # Höhen im Hallschwanz dämpfen (einfacher gleitender Mittelwert)
        k = np.ones(STYLE["ir_smooth"]) / STYLE["ir_smooth"]
        ir = np.stack([np.convolve(ir[:, c], k, mode="same") for c in range(2)], axis=1)
        ir[: int(0.012 * SR)] = 0                           # kleine Vorverzögerung
        _IR = ir / np.sqrt((ir ** 2).sum(axis=0))
    n = len(x) + len(_IR)
    size = 1 << (n - 1).bit_length()
    wet = np.stack([np.fft.irfft(np.fft.rfft(x[:, c], size) * np.fft.rfft(_IR[:, c], size), size)[:n]
                    for c in range(2)], axis=1)
    dry = np.vstack([x, np.zeros((len(_IR), 2))])
    out = dry + mix * wet
    # Nachklang auf ein sinnvolles Ende kürzen
    level = np.abs(out).max(axis=1)
    last = np.nonzero(level > level.max() * STYLE["tail"])[0]
    out = out[: (last[-1] + 1) if len(last) else len(out)]
    tail = min(len(out), int(0.05 * SR))
    out[-tail:] *= np.linspace(1, 0, tail)[:, None]
    return out


def finish(x, peak_db=-6.0, room=0.16):
    x = reverb(x, room * STYLE["room"]) if room else x
    peak = np.abs(x).max() + 1e-9
    return x / peak * 10 ** (peak_db / 20)


# ---- Die Klänge ----------------------------------------------------------------
# D-Dur-pentatonisch: D E F# A B

def login():
    return finish(seq((0.00, glass(note("D5"), 1.6, 0.8, decay=2.2, pan=-0.2)),
                      (0.11, glass(note("A5"), 1.5, 0.7, decay=2.4)),
                      (0.22, glass(note("D6"), 1.4, 0.6, decay=2.6, pan=0.2)),
                      (0.36, glass(note("F#6"), 1.3, 0.45, decay=2.8, pan=0.3))), -5, 0.22)


def logout():
    return finish(seq((0.00, glass(note("F#6"), 1.2, 0.5, decay=2.8, pan=0.3)),
                      (0.12, glass(note("D6"), 1.3, 0.6, decay=2.6, pan=0.1)),
                      (0.24, glass(note("A5"), 1.4, 0.7, decay=2.4, pan=-0.1)),
                      (0.38, glass(note("D5"), 1.6, 0.8, decay=2.2, pan=-0.2))), -6, 0.22)


def info():          # freundliches Ding-dong nach oben
    return finish(seq((0.00, glass(note("A5"), 0.8, 0.8, decay=5)),
                      (0.09, glass(note("D6"), 0.9, 0.9, decay=4.5))), -7)


def message():       # leiser, kürzer als info
    return finish(seq((0.00, glass(note("B5"), 0.6, 0.7, decay=6)),
                      (0.075, glass(note("E6"), 0.7, 0.8, decay=5.5))), -9)


def email():         # drei Töne
    return finish(seq((0.00, glass(note("D6"), 0.6, 0.6, decay=6)),
                      (0.08, glass(note("F#6"), 0.6, 0.65, decay=6)),
                      (0.16, glass(note("A6"), 0.8, 0.75, decay=5))), -8)


def question():      # nach oben, offen
    return finish(seq((0.00, glass(note("E5"), 0.7, 0.7, decay=5)),
                      (0.10, glass(note("B5"), 0.9, 0.8, decay=4))), -7)


def warning():       # zweimal derselbe Ton, etwas tiefer
    return finish(seq((0.00, glass(note("F#5"), 0.5, 0.9, decay=6, bright=1.3)),
                      (0.14, glass(note("F#5"), 0.8, 0.8, decay=5, bright=1.3))), -6)


def error():         # nach unten, dunkler
    return finish(seq((0.00, glass(note("B4"), 0.6, 0.9, decay=6, bright=1.4)),
                      (0.12, glass(note("F#4"), 0.9, 1.0, decay=4.5, bright=1.4))), -5)


def critical():
    return finish(seq((0.00, glass(note("B4"), 0.5, 0.9, decay=6, bright=1.5)),
                      (0.11, glass(note("F#4"), 0.5, 0.9, decay=6, bright=1.5)),
                      (0.22, glass(note("D4"), 1.0, 1.0, decay=4, bright=1.5))), -4)


def bell():          # einzelner kurzer Glas-Ping
    return finish(glass(note("A6"), 0.5, 1.0, decay=8), -12, 0.1)


def volume():        # sehr leises, kurzes Tick – kommt beim Drehen oft hintereinander
    return finish(tick(1500, 0.045), -16, 0)


def button():
    return finish(tick(2200, 0.03), -20, 0)


def device_added():
    return finish(seq((0.00, glass(note("D6"), 0.4, 0.8, decay=8)),
                      (0.07, glass(note("A6"), 0.6, 0.8, decay=7))), -8, 0.12)


def device_removed():
    return finish(seq((0.00, glass(note("A6"), 0.4, 0.8, decay=8)),
                      (0.07, glass(note("D6"), 0.6, 0.8, decay=7))), -8, 0.12)


def plug():
    return finish(seq((0.00, tick(900, 0.04, 0.8)),
                      (0.03, glass(note("D5"), 0.5, 0.7, decay=7)),
                      (0.09, glass(note("A5"), 0.7, 0.8, decay=6))), -8, 0.12)


def unplug():
    return finish(seq((0.00, tick(900, 0.04, 0.8)),
                      (0.03, glass(note("A5"), 0.5, 0.7, decay=7)),
                      (0.09, glass(note("D5"), 0.7, 0.8, decay=6))), -8, 0.12)


def battery_low():
    return finish(seq((0.00, glass(note("E5"), 0.5, 0.8, decay=6, bright=1.2)),
                      (0.13, glass(note("B4"), 0.7, 0.9, decay=5, bright=1.2)),
                      (0.42, glass(note("E5"), 0.5, 0.6, decay=6, bright=1.2)),
                      (0.55, glass(note("B4"), 0.8, 0.7, decay=5, bright=1.2))), -6)


def battery_full():
    return finish(seq((0.00, glass(note("A5"), 0.5, 0.7, decay=6)),
                      (0.08, glass(note("D6"), 0.5, 0.75, decay=6)),
                      (0.16, glass(note("F#6"), 0.6, 0.7, decay=5)),
                      (0.24, glass(note("A6"), 0.9, 0.65, decay=4))), -8)


def success():
    return finish(seq((0.00, glass(note("D6"), 0.5, 0.7, decay=6)),
                      (0.07, glass(note("F#6"), 0.5, 0.7, decay=6)),
                      (0.14, glass(note("A6"), 0.5, 0.7, decay=6)),
                      (0.21, glass(note("D7"), 1.0, 0.6, decay=3.5))), -7)


def failure():
    return finish(seq((0.00, glass(note("E5"), 0.5, 0.8, decay=6, bright=1.3)),
                      (0.13, glass(note("C5"), 0.9, 0.9, decay=4.5, bright=1.3))), -6)


def partial():
    return finish(glass(note("A5"), 0.7, 1.0, decay=5), -9)


def sent():          # kurzer Luftzug nach oben plus Ping
    return finish(seq((0.00, swoosh(0.22, 700, 5000, 0.5)),
                      (0.14, glass(note("A6"), 0.5, 0.6, decay=8))), -10, 0.1)


def contact_in():
    return finish(seq((0.00, glass(note("F#6"), 0.4, 0.7, decay=8)),
                      (0.06, glass(note("B6"), 0.5, 0.7, decay=7))), -10)


def shutter():       # Auslöser: zwei kurze, gedämpfte Klicks (Screenshot, Kamera)
    first = swoosh(0.025, 3200, 1800, 0.9, 0.5)
    second = swoosh(0.035, 2400, 1200, 0.7, 0.5)
    parts = [(0.00, first), (0.07, second)]
    if STYLE is VARIANTS["tiefe"]:
        parts.append((0.0, thump(90, 0.08, 0.5)))
    return finish(seq(*parts), -10, 0.08)


def trash():         # Rascheln nach unten
    return finish(seq((0.00, swoosh(0.30, 4500, 900, 0.9, 0.6)),
                      (0.10, swoosh(0.25, 3000, 500, 0.6, 0.6))), -9, 0.08)


def service_login():
    return finish(seq((0.00, glass(note("A5"), 0.6, 0.7, decay=5)),
                      (0.08, glass(note("D6"), 0.8, 0.7, decay=4))), -9)


def service_logout():
    return finish(seq((0.00, glass(note("D6"), 0.6, 0.7, decay=5)),
                      (0.08, glass(note("A5"), 0.8, 0.7, decay=4))), -9)


def ring():          # Anruf / Wecker: Muster zweimal
    pat = lambda s: [(s + 0.00, glass(note("D6"), 0.5, 0.8, decay=5)),
                     (s + 0.10, glass(note("A6"), 0.5, 0.8, decay=5)),
                     (s + 0.20, glass(note("F#6"), 0.5, 0.8, decay=5)),
                     (s + 0.30, glass(note("A6"), 0.9, 0.8, decay=4))]
    return finish(seq(*pat(0.0), *pat(1.1)), -6)


# ---- Aura: eigene Melodien ----------------------------------------------------
# As-Dur-lydisch / Es-Dur (As B C Es F G), offene Akkorde mit None und Septime,
# oft zwei Töne gleichzeitig statt nacheinander – klingt weicher und „runder“.

def chord(names, start=0.0, dur=0.8, amp=0.8, decay=4.0, roll=0.0, bright=1.0, spread=0.3):
    """Mehrere Töne fast gleichzeitig (roll = Abstand beim Auffächern)."""
    k = len(names)
    return [(start + i * roll,
             tine(note(n), dur, amp / np.sqrt(k), decay, bright,
                  spread * (2 * i / (k - 1) - 1) if k > 1 else 0.0))
            for i, n in enumerate(names)]


def a_login():
    # kurzer, sanft aufsteigender Akkord – hell, schwebend, wie ein dezentes
    # digitales Glockenspiel über einer leisen Fläche
    return finish(seq((0.00, airpad([note("Ab3"), note("Eb4"), note("C5"), note("G5")], 2.0, 0.35, 0.35)),
                      *chord(["Ab5", "C6", "Eb6", "G6", "Bb6"], 0.0, 1.2, 1.0, 2.8, roll=0.075, spread=0.45),
                      (0.42, tine(note("Eb7"), 0.9, 0.22, 3.4, 0.8, 0.25))), -8, 0.3)


def a_logout():
    return finish(seq((0.00, airpad([note("Eb3"), note("Bb3"), note("G4")], 1.7, 0.3, 0.25)),
                      *chord(["Bb6", "G6", "Eb6", "Bb5"], 0.0, 1.1, 0.9, 3.0, roll=0.08, spread=-0.4)), -9, 0.28)


def a_info():         # „Pling“ in der warmen, gedämpften Farbe des Fehlertons, nach oben
    return finish(seq((0.00, tine(note("Eb5"), 0.35, 0.45, 9, 0.35, 0.0)),
                      (0.06, tine(note("Bb5"), 1.0, 1.0, 3.8, 0.35, 0.0))), -9, 0.22)


def a_message():      # wie Info, kürzer und leiser
    return finish(seq((0.00, tine(note("G5"), 0.3, 0.45, 10, 0.35, 0.0)),
                      (0.05, tine(note("Eb6"), 0.7, 1.0, 5.0, 0.35, 0.0))), -12, 0.2)


def a_email():
    return finish(seq((0.00, tine(note("Bb4"), 0.3, 0.45, 9, 0.35, -0.1)),
                      (0.07, tine(note("Eb5"), 0.3, 0.6, 9, 0.35, 0.0)),
                      (0.14, tine(note("Bb5"), 1.0, 1.0, 3.8, 0.35, 0.1))), -9, 0.22)


def a_question():
    return finish(seq((0.00, tine(note("C5"), 0.4, 0.6, 8, 0.35, -0.1)),
                      (0.09, tine(note("F5"), 0.9, 1.0, 4, 0.35, 0.1))), -9, 0.2)


def a_warning():      # gedämpft, mittlere Lage
    return finish(seq((0.00, tine(note("F5"), 0.9, 1.0, 4.0, 0.35, 0.0)),
                      (0.00, tine(note("C5"), 0.9, 0.4, 4.5, 0.25, 0.0))), -9, 0.2)


def a_error():        # tiefer, gedämpfter Ton – aufmerksam, nicht aggressiv
    return finish(seq((0.00, tine(note("Bb4"), 0.35, 0.45, 9, 0.3, 0.0)),
                      (0.06, tine(note("Eb4"), 1.0, 1.0, 3.8, 0.3, 0.0))), -8, 0.2)


def a_critical():
    return finish(seq((0.00, tine(note("Bb4"), 0.5, 0.8, 7, 0.35, 0.0)),
                      (0.18, tine(note("Eb4"), 1.1, 1.0, 3.5, 0.35, 0.0)),
                      (0.18, tine(note("Bb3"), 1.1, 0.5, 3.5, 0.25, 0.0))), -6, 0.2)


def a_bell():
    return finish(tine(note("G5"), 0.5, 1.0, 8, 0.35, 0.0), -14, 0.12)


def a_device_added():    # „Einstecken“: zwei kurze Töne nach oben
    return finish(seq((0.00, tine(note("Eb6"), 0.12, 0.8, 18, 0.5, -0.1)),
                      (0.08, tine(note("Bb6"), 0.25, 0.9, 12, 0.5, 0.1))), -11, 0.1)


def a_device_removed():  # „Ausstecken“: dieselben Töne nach unten
    return finish(seq((0.00, tine(note("Bb6"), 0.12, 0.8, 18, 0.5, 0.1)),
                      (0.08, tine(note("Eb6"), 0.25, 0.9, 12, 0.5, -0.1))), -11, 0.1)


def a_plug():
    return finish(seq((0.00, tick(900, 0.03, 0.5)),
                      (0.04, tine(note("Ab5"), 0.12, 0.8, 18, 0.5, -0.1)),
                      (0.12, tine(note("Eb6"), 0.25, 0.9, 12, 0.5, 0.1))), -11, 0.1)


def a_unplug():
    return finish(seq((0.00, tick(900, 0.03, 0.5)),
                      (0.04, tine(note("Eb6"), 0.12, 0.8, 18, 0.5, 0.1)),
                      (0.12, tine(note("Ab5"), 0.25, 0.9, 12, 0.5, -0.1))), -11, 0.1)


def a_battery_low():
    return finish(seq((0.00, tine(note("F5"), 0.5, 0.9, 6, 0.35, 0.0)),
                      (0.16, tine(note("C5"), 0.9, 1.0, 4, 0.3, 0.0))), -9, 0.2)


def a_battery_full():
    return finish(seq(*chord(["Eb5", "G5", "Bb5"], 0.0, 0.9, 1.0, 4, roll=0.08, bright=0.35, spread=0.3)), -10, 0.22)


def a_success():
    return finish(seq(*chord(["Eb5", "G5", "Bb5", "Eb6"], 0.0, 0.9, 1.0, 4, roll=0.06, bright=0.35, spread=0.3)), -9, 0.22)


def a_failure():
    return finish(seq((0.00, tine(note("C5"), 0.4, 0.6, 8, 0.35, 0.0)),
                      (0.09, tine(note("Ab4"), 0.9, 1.0, 4.0, 0.3, 0.0))), -9, 0.2)


def a_partial():
    return finish(tine(note("C6"), 0.7, 1.0, 5, 0.35, 0.0), -11, 0.2)


def a_sent():
    return finish(seq((0.0, swoosh(0.2, 800, 4500, 0.35, 0.5)),
                      (0.12, tine(note("Bb5"), 0.5, 0.7, 8, 0.35, 0.2))), -12, 0.12)


def a_contact_in():
    return finish(seq((0.0, tine(note("G5"), 0.3, 0.5, 9, 0.35, -0.1)),
                      (0.06, tine(note("C6"), 0.6, 0.9, 6, 0.35, 0.1))), -12, 0.2)


def a_service_login():
    return finish(seq((0.0, tine(note("Ab4"), 0.4, 0.6, 8, 0.35, -0.1)),
                      (0.08, tine(note("Eb5"), 0.8, 0.9, 4.5, 0.35, 0.1))), -10, 0.2)


def a_service_logout():
    return finish(seq((0.0, tine(note("Eb5"), 0.4, 0.6, 8, 0.35, 0.1)),
                      (0.08, tine(note("Ab4"), 0.8, 0.9, 4.5, 0.35, -0.1))), -10, 0.2)


def a_trash():        # kurzer, sauberer Wusch nach unten
    return finish(swoosh(0.26, 3800, 700, 1.0, 0.45), -13, 0.06)


def a_ring():         # Erinnerung: mehrere sanfte Töne hintereinander, zweimal
    notes = ["Eb5", "G5", "Bb5", "G5", "Eb6"]
    pat = lambda s: [(s + 0.16 * i, tine(note(n), 0.6 if i < 4 else 1.0, 0.85, 4.5, 0.35,
                                         0.25 * ((i % 2) * 2 - 1)))
                     for i, n in enumerate(notes)]
    return finish(seq(*pat(0.0), *pat(1.5)), -8, 0.22)


AURA = {login: a_login, logout: a_logout, info: a_info, message: a_message, email: a_email,
        question: a_question, warning: a_warning, error: a_error, critical: a_critical,
        bell: a_bell, device_added: a_device_added, device_removed: a_device_removed,
        plug: a_plug, unplug: a_unplug, battery_low: a_battery_low,
        battery_full: a_battery_full, success: a_success, failure: a_failure,
        partial: a_partial, sent: a_sent, contact_in: a_contact_in,
        service_login: a_service_login, service_logout: a_service_logout, ring: a_ring,
        trash: a_trash}


SOUNDS = {
    "desktop-login": login, "theme-demo": login,
    "desktop-logout": logout,
    "service-login": service_login, "service-logout": service_logout,
    "dialog-information": info, "dialog-question": question, "media-insert-request": question,
    "dialog-warning": warning, "dialog-warning-auth": warning,
    "dialog-error": error, "dialog-error-serious": error, "dialog-error-critical": critical,
    "message-new-instant": message, "message-highlight": message, "message-attention": info,
    "message-new-email": email, "message-sent-instant": sent, "message-contact-out": sent,
    "message-contact-in": contact_in,
    "bell": bell, "bell-window-system": bell,
    "audio-volume-change": volume,
    "button-pressed": button, "button-pressed-modifier": button, "completion-rotation": button,
    "device-added": device_added, "device-removed": device_removed,
    "power-plug": plug, "power-unplug": unplug,
    "battery-low": battery_low, "battery-caution": battery_low, "battery-full": battery_full,
    "outcome-success": success, "completion-success": success, "complete-media-burn": success,
    "game-over-winner": success,
    "outcome-failure": failure, "completion-fail": failure, "complete-media-error": failure,
    "game-over-loser": failure,
    "completion-partial": partial,
    "trash-empty": trash,
    "camera-shutter": shutter, "screen-capture": shutter,
    "complete": success, "message": message, "window-attention": message,
    "window-question": question, "suspend-error": error,
    "network-connectivity-established": device_added, "network-connectivity-lost": device_removed,
    # bewusst nicht: audio-channel-*/audio-test-signal – das sind gesprochene
    # Lautsprecher-Tests („vorne links“), die sollen aus freedesktop kommen
    "phone-incoming-call": ring, "alarm-clock-elapsed": ring,
}


def write_oga(x, path, tmp):
    wav = Path(tmp) / "x.wav"
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(wav), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(wav),
                    "-c:a", "libvorbis", "-q:a", "6", str(path)], check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--variant", default="glas", choices=VARIANTS)
    ap.add_argument("--only", help="nur diesen Klang erzeugen (zum Ausprobieren)")
    args = ap.parse_args()
    global STYLE
    STYLE = VARIANTS[args.variant]
    out = Path(args.out).expanduser()
    if out.exists() and not args.only:
        shutil.rmtree(out)
    (out / "stereo").mkdir(parents=True, exist_ok=True)
    (out / "index.theme").write_text(
        f"[Sound Theme]\nName={STYLE['name']}\nComment={STYLE['comment']}\n"
        "Inherits=freedesktop\nDirectories=stereo\nExample=theme-demo\n\n"
        "[stereo]\nOutputProfile=stereo\n")
    cache = {}
    with tempfile.TemporaryDirectory() as tmp:
        for name, fn in SOUNDS.items():
            if args.variant == "aura":
                fn = AURA.get(fn, fn)
            if args.only and name != args.only:
                continue
            target = out / "stereo" / f"{name}.oga"
            if fn in cache:                               # gleiche Klänge nur einmal rechnen
                shutil.copyfile(cache[fn], target)
            else:
                write_oga(fn(), target, tmp)
                cache[fn] = target
    print(f"{len(SOUNDS) if not args.only else 1} Klänge nach {out}")


if __name__ == "__main__":
    main()
