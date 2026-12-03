"""
Part 5 — Combat-depth and ambience SFX recipes (9 cues).

Prepared ahead of the proposals in `plans/research/referencias-hack-and-slash.md` (style rank,
elites with armour, perfect dodge, coup de grâce, parry cue) plus the first two ambience loops.
No `Config.SFX` cue points at these yet: a cue is added in the same change as the feature that
plays it, so the config never carries keys nothing reads.
"""

from __future__ import annotations

import math

import numpy as np

from audio_dsp import (
    SR,
    bandpass,
    cathedral_reverb,
    chain_clinks,
    env_ad,
    env_exp,
    finalize,
    formant_voice,
    glass_shards,
    highpass,
    lowpass,
    modal_ring,
    place_event,
    rng_for,
    sine_sweep,
    soft_clip,
    sub_impact,
    swept_noise,
    time_grid,
)

# Ambience loops are rendered LOOP_SECONDS + LOOP_XFADE long and the tail is crossfaded onto the
# head, so the last sample flows into the first. `finalize` is not used on them: its de-click
# fades would put an audible dip at every loop point.
LOOP_SECONDS = 24.0
LOOP_XFADE = 2.0
AMBIENCE_PEAK_DB = -3.0


def _blade_ring(duration: float, base: float, tau: float = 0.35) -> np.ndarray:
    t = time_grid(duration)
    return modal_ring(
        t,
        [base, base * 1.51, base * 2.37, base * 3.62],
        [tau, tau * 0.7, tau * 0.45, tau * 0.25],
        [0.55, 0.4, 0.28, 0.16],
        attack=0.0008,
    )


def _organ_chord(t: np.ndarray, notes: list[float], attack: float, decay_pow: float) -> np.ndarray:
    out = np.zeros_like(t)
    for i, f in enumerate(notes):
        ph = 2.0 * math.pi * f * t
        voice = 0.62 * np.sin(ph) + 0.25 * np.sin(2 * ph) + 0.13 * np.sin(3 * ph)
        out += voice * env_ad(t, attack + i * 0.012, decay_pow) / (1.0 + i * 0.2)
    return out


def style_rank_up() -> np.ndarray:
    """Rank letter climbs: rising blade shing + short choir 'ah' swell in stone reverb."""
    t = time_grid(1.15)
    rng = rng_for("style-rank-up.ogg")
    out = np.zeros_like(t)

    shing = swept_noise(time_grid(0.22), rng, 1800.0, 7200.0, 0.4) * env_ad(time_grid(0.22), 0.02, 1.6)
    place_event(out, shing, 0.0, 0.55)
    place_event(out, _blade_ring(0.9, 1318.5, 0.32), 0.05, 0.7)

    tv = time_grid(0.8)
    choir = formant_voice(tv, rng, 392.0, 523.25, [(800.0, 260.0, 1.0), (1150.0, 300.0, 0.7)], breath=0.18)
    place_event(out, choir * env_ad(tv, 0.12, 1.4), 0.08, 0.45)
    return finalize(cathedral_reverb(soft_clip(out, 1.2), 0.5, 0.3))


def style_rank_sss() -> np.ndarray:
    """Top rank: organ chord hit + choir burst + bell toll + blade shing, long cathedral tail."""
    t = time_grid(2.2)
    rng = rng_for("style-rank-sss.ogg")
    out = np.zeros_like(t)

    out += 0.6 * _organ_chord(t, [146.83, 220.0, 293.66, 369.99, 440.0, 587.33], 0.02, 1.6)
    place_event(out, sub_impact(time_grid(0.5), 120.0, 38.0, 0.18), 0.0, 0.7)

    tv = time_grid(1.4)
    choir = formant_voice(tv, rng, 293.66, 311.13, [(700.0, 240.0, 1.0), (1100.0, 280.0, 0.75)], breath=0.2)
    place_event(out, choir * env_ad(tv, 0.05, 1.8), 0.02, 0.5)

    bell = modal_ring(time_grid(2.0), [587.33, 1174.66, 1760.0, 2349.3], [0.9, 0.6, 0.4, 0.25], [0.5, 0.3, 0.2, 0.1])
    place_event(out, bell, 0.04, 0.55)
    place_event(out, _blade_ring(1.1, 1567.98, 0.4), 0.0, 0.5)
    return finalize(cathedral_reverb(soft_clip(out, 1.3), 0.58, 0.34))


def perfect_dodge() -> np.ndarray:
    """Time bends: fast whoosh collapses into a slowed reverse swell, glass shimmer, heartbeat."""
    t = time_grid(1.5)
    rng = rng_for("perfect-dodge.ogg")
    out = np.zeros_like(t)

    tw = time_grid(0.18)
    place_event(out, swept_noise(tw, rng, 900.0, 4800.0, 0.5) * env_ad(tw, 0.03, 1.2), 0.0, 0.7)

    # Reverse swell: a decaying chord read backwards, so it grows into the slowed moment.
    ts = time_grid(1.1)
    swell = modal_ring(ts, [220.0, 329.63, 440.0, 659.25], [0.5, 0.45, 0.4, 0.3], [0.5, 0.4, 0.35, 0.2])[::-1]
    bend = sine_sweep(ts, 880.0, 220.0, curve=0.6) * env_ad(ts, 0.05, 1.1) * 0.25
    place_event(out, swell * 0.8 + bend, 0.12, 0.75)

    place_event(out, glass_shards(1.0, rng, count=18, spread=0.6, base_freq=3200.0), 0.1, 0.32)
    for onset in (0.25, 0.62):
        place_event(out, sub_impact(time_grid(0.22), 90.0, 42.0, 0.07), onset, 0.6)
    return finalize(cathedral_reverb(out, 0.5, 0.3))


def elite_spawn() -> np.ndarray:
    """Elite arrives: low brass drone swell, heavy chains, distorted iron bell, dark crackle."""
    t = time_grid(2.0)
    rng = rng_for("elite-spawn.ogg")
    out = np.zeros_like(t)

    drone = formant_voice(t, rng, 55.0, 49.0, [(220.0, 160.0, 1.0), (480.0, 220.0, 0.6)], breath=0.25)
    out += 0.7 * lowpass(drone, 900.0) * env_ad(t, 0.6, 1.3)
    out += 0.45 * chain_clinks(2.0, rng, count=14, start_s=0.15, span_s=0.9, bright=0.7)

    bell = soft_clip(modal_ring(time_grid(1.4), [196.0, 277.2, 466.2, 739.9], [0.7, 0.5, 0.3, 0.2], [0.6, 0.4, 0.3, 0.2]), 2.6)
    place_event(out, bell, 0.55, 0.55)

    crackle = highpass(rng.standard_normal(len(t)), 2500.0) * (rng.random(len(t)) > 0.996)
    out += 0.5 * crackle * env_ad(t, 0.7, 1.0)
    return finalize(cathedral_reverb(soft_clip(out, 1.4), 0.5, 0.28))


def armor_break() -> np.ndarray:
    """Armour shatters: metal plate crack, burst, stained glass and iron debris on stone."""
    t = time_grid(1.4)
    rng = rng_for("armor-break.ogg")
    out = np.zeros_like(t)

    tc = time_grid(0.06)
    place_event(out, highpass(rng.standard_normal(len(tc)), 1500.0) * env_exp(tc, 0.0005, 0.012), 0.0, 0.8)
    plate = modal_ring(time_grid(0.7), [310.0, 487.0, 812.0, 1290.0, 2040.0], [0.3, 0.22, 0.15, 0.1, 0.06], [0.5, 0.45, 0.35, 0.25, 0.15])
    place_event(out, soft_clip(plate, 2.0), 0.04, 0.7)
    place_event(out, sub_impact(time_grid(0.4), 160.0, 40.0, 0.12), 0.04, 0.9)

    place_event(out, glass_shards(1.2, rng, count=28, spread=0.5, base_freq=2100.0), 0.07, 0.55)
    place_event(out, chain_clinks(1.2, rng, count=10, start_s=0.12, span_s=0.7, bright=0.6), 0.0, 0.35)
    return finalize(cathedral_reverb(out, 0.42, 0.22))


def parry_cue() -> np.ndarray:
    """A parryable attack is coming: one bright blade-edge glint with a short golden shimmer."""
    t = time_grid(0.6)
    rng = rng_for("parry-cue.ogg")
    out = np.zeros_like(t)
    place_event(out, _blade_ring(0.55, 2637.0, 0.16), 0.0, 0.85)
    shimmer = bandpass(rng.standard_normal(len(t)), 6000.0, 11000.0) * env_ad(t, 0.01, 2.2)
    out += 0.12 * shimmer
    return finalize(cathedral_reverb(out, 0.35, 0.18))


def coup_de_grace() -> np.ndarray:
    """Finishing blow: heavy slash through armour, meaty impact, beat of silence, healing chime."""
    t = time_grid(1.6)
    rng = rng_for("coup-de-grace.ogg")
    out = np.zeros_like(t)

    tw = time_grid(0.16)
    place_event(out, swept_noise(tw, rng, 4200.0, 900.0, 0.5) * env_ad(tw, 0.02, 1.4), 0.0, 0.75)
    place_event(out, sub_impact(time_grid(0.45), 150.0, 34.0, 0.16), 0.12, 1.0)
    meat = lowpass(rng.standard_normal(int(0.12 * SR)), 1400.0) * env_exp(time_grid(0.12), 0.002, 0.03)
    place_event(out, meat, 0.12, 0.7)
    place_event(out, soft_clip(modal_ring(time_grid(0.3), [420.0, 690.0, 1130.0], [0.08, 0.06, 0.04], [0.5, 0.4, 0.3]), 1.8), 0.12, 0.5)

    chime = modal_ring(time_grid(0.9), [880.0, 1318.5, 1760.0], [0.4, 0.3, 0.22], [0.4, 0.3, 0.2], attack=0.015)
    place_event(out, chime, 0.6, 0.45)
    return finalize(cathedral_reverb(soft_clip(out, 1.3), 0.45, 0.26))


def _seamless_loop(raw: np.ndarray) -> np.ndarray:
    """Crossfade the extra tail onto the head so the buffer loops without a seam."""
    loop_n = int(round(LOOP_SECONDS * SR))
    xf = int(round(LOOP_XFADE * SR))
    body = raw[:loop_n].copy()
    tail = raw[loop_n : loop_n + xf]
    ramp = np.linspace(0.0, 1.0, xf)
    body[:xf] = body[:xf] * np.sqrt(ramp) + tail * np.sqrt(1.0 - ramp)
    body -= float(np.mean(body))
    peak = float(np.max(np.abs(body)))
    return np.clip(body * (10.0 ** (AMBIENCE_PEAK_DB / 20.0)) / max(peak, 1e-9), -0.99, 0.99)


def _scatter(out: np.ndarray, rng: np.random.Generator, event_fn, count: int, gain: tuple[float, float]) -> None:
    span = len(out) / SR
    for _ in range(count):
        ev = event_fn()
        onset = float(rng.uniform(0.0, max(span - len(ev) / SR, 0.0)))
        place_event(out, ev, onset, float(rng.uniform(*gain)))


def _drip(rng: np.random.Generator) -> np.ndarray:
    f = float(rng.uniform(1100.0, 2300.0))
    ts = time_grid(0.25)
    return modal_ring(ts, [f, f * 1.9], [0.05, 0.03], [0.6, 0.3], pitch_bend=1.25)


def amb_cathedral_loop() -> np.ndarray:
    """Abandoned cathedral: wind through broken glass, faint organ drone, creaks, drips."""
    t = time_grid(LOOP_SECONDS + LOOP_XFADE)
    rng = rng_for("amb-cathedral-loop.ogg")
    noise = rng.standard_normal(len(t))

    gust = 0.55 + 0.45 * np.sin(2.0 * math.pi * t / 13.0) * np.sin(2.0 * math.pi * t / 7.3 + 1.1)
    wind = bandpass(noise, 250.0, 1100.0, order=2) * gust + 0.4 * bandpass(noise, 1800.0, 3200.0, order=2) * gust**2
    trem = 1.0 + 0.08 * np.sin(2.0 * math.pi * 0.21 * t)
    organ = sum(np.sin(2.0 * math.pi * f * t) / (1.0 + i) for i, f in enumerate([73.42, 110.0, 146.83, 220.0]))
    out = 0.55 * wind + 0.12 * organ * trem

    def creak() -> np.ndarray:
        tc = time_grid(float(rng.uniform(0.35, 0.7)))
        return swept_noise(tc, rng, float(rng.uniform(300.0, 500.0)), float(rng.uniform(600.0, 900.0)), 0.15) * env_ad(tc, 0.1, 1.2)

    _scatter(out, rng, creak, 4, (0.08, 0.16))
    _scatter(out, rng, lambda: _drip(rng), 14, (0.05, 0.12))
    return _seamless_loop(cathedral_reverb(out, 0.55, 0.35))


def amb_crypt_loop() -> np.ndarray:
    """Deep crypt: sub rumble drone, swaying chains, faint whispers, drips, torch crackle."""
    t = time_grid(LOOP_SECONDS + LOOP_XFADE)
    rng = rng_for("amb-crypt-loop.ogg")
    noise = rng.standard_normal(len(t))

    # The detuned pair beats at 0.7 Hz; at equal strength that throb swung the level by ~7 dB
    # every 1.4 s and read as a pulse rather than a room, so the second voice stays quiet.
    drone = np.sin(2.0 * math.pi * 41.2 * t) + 0.3 * np.sin(2.0 * math.pi * 41.9 * t) + 0.3 * np.sin(2.0 * math.pi * 82.4 * t)
    rumble = lowpass(noise, 140.0, order=2) * (0.7 + 0.3 * np.sin(2.0 * math.pi * t / 9.0))
    crackle = highpass(noise, 3000.0) * (rng.random(len(t)) > 0.9975) + 0.15 * lowpass(noise, 700.0, order=2)
    out = 0.35 * drone + 0.9 * rumble + 0.18 * crackle

    def chains() -> np.ndarray:
        return chain_clinks(1.4, rng, count=int(rng.integers(4, 9)), span_s=1.1, bright=0.55)

    def whisper() -> np.ndarray:
        tw = time_grid(float(rng.uniform(0.8, 1.5)))
        f0 = float(rng.uniform(140.0, 200.0))
        v = formant_voice(tw, rng, f0, f0 * 0.9, [(1600.0, 900.0, 1.0), (2800.0, 1200.0, 0.6)], breath=3.0)
        return highpass(v, 900.0) * env_ad(tw, 0.3, 1.2)

    _scatter(out, rng, chains, 5, (0.08, 0.16))
    _scatter(out, rng, whisper, 4, (0.04, 0.08))
    _scatter(out, rng, lambda: _drip(rng), 10, (0.05, 0.1))
    return _seamless_loop(cathedral_reverb(out, 0.6, 0.38))


DEPTH_RECIPES = {
    "style-rank-up.ogg": style_rank_up,
    "style-rank-sss.ogg": style_rank_sss,
    "perfect-dodge.ogg": perfect_dodge,
    "elite-spawn.ogg": elite_spawn,
    "armor-break.ogg": armor_break,
    "parry-cue.ogg": parry_cue,
    "coup-de-grace.ogg": coup_de_grace,
    "amb-cathedral-loop.ogg": amb_cathedral_loop,
    "amb-crypt-loop.ogg": amb_crypt_loop,
}
