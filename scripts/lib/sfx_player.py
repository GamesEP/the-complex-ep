"""
Part 2A — Player combat feedback & active ability SFX recipes.
Each function returns normalized mono float64 samples at 44,100 Hz.
"""

from __future__ import annotations

import math

import numpy as np

from audio_dsp import (
    SR,
    bandpass,
    cathedral_reverb,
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
    saw_sweep,
    sine_sweep,
    soft_clip,
    sub_impact,
    swept_noise,
    time_grid,
)


def player_double_jump() -> np.ndarray:
    t = time_grid(0.28)
    rng = rng_for("player-double-jump.ogg")
    whoosh = swept_noise(t, rng, 420.0, 2200.0, 0.5) * env_ad(t, 0.025, 2.1)
    pop = sine_sweep(t, 190.0, 520.0, 0.7) * env_exp(t, 0.004, 0.055)
    shimmer = modal_ring(t, [880.0, 1320.0], [0.06, 0.04], [0.22, 0.14], attack=0.008)
    return finalize(0.75 * whoosh + 0.55 * pop + 0.25 * shimmer)


def player_hurt() -> np.ndarray:
    t = time_grid(0.26)
    rng = rng_for("player-hurt.ogg")
    thud = sub_impact(t, 155.0, 46.0, 0.085)
    crunch = bandpass(rng.standard_normal(len(t)), 420.0, 2100.0) * env_exp(t, 0.002, 0.048)
    armor = modal_ring(t, [310.0, 495.0, 740.0], [0.045, 0.032, 0.02], [0.35, 0.22, 0.14])
    return finalize(soft_clip(0.9 * thud + 0.75 * crunch + 0.35 * armor, 1.8))


def player_stunned() -> np.ndarray:
    t = time_grid(0.54)
    rng = rng_for("player-stunned.ogg")
    hit = sub_impact(t, 135.0, 36.0, 0.14)
    # Disorienting dark iron bell ring + slight downward detune.
    ring = modal_ring(
        t,
        [510.0, 768.0, 1142.0, 1620.0],
        [0.28, 0.22, 0.16, 0.10],
        [0.55, 0.42, 0.28, 0.16],
        pitch_bend=0.92,
    )
    wobble = 0.8 + 0.2 * np.sin(2.0 * math.pi * 13.0 * t)
    grit = bandpass(rng.standard_normal(len(t)), 600.0, 2800.0) * env_exp(t, 0.002, 0.06)
    return finalize(cathedral_reverb(0.75 * hit + 0.65 * ring * wobble + 0.3 * grit, 0.35, 0.22))


def ability_stinger() -> np.ndarray:
    """DMC-style piercing thrust: supersonic launch crack + razor steel whine + Mach tail."""
    t = time_grid(0.50)
    rng = rng_for("ability-stinger.ogg")
    jet = swept_noise(t, rng, 3200.0, 480.0, 0.48) * env_ad(t, 0.014, 1.8)
    steel = modal_ring(t, [1420.0, 2380.0, 3760.0], [0.18, 0.14, 0.09], [0.45, 0.32, 0.22], pitch_bend=1.12)
    punch = sub_impact(t, 220.0, 52.0, 0.09)
    crack = highpass(rng.standard_normal(len(t)), 3600.0) * env_exp(t, 0.001, 0.022)
    return finalize(soft_clip(0.85 * jet + 0.65 * steel + 0.7 * punch + 0.45 * crack, 1.5))


def ability_overdrive_charge() -> np.ndarray:
    """Dimensional judgment lock-on channel: rising dark crystal vacuum tension."""
    t = time_grid(0.72)
    rng = rng_for("ability-overdrive-charge.ogg")
    rise = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0) ** 1.4
    suction = swept_noise(t, rng, 280.0, 4400.0, 0.42) * rise
    hum = saw_sweep(t, 110.0, 330.0, harmonics=7) * (0.35 + 0.65 * rise)
    hum = bandpass(hum, 120.0, 2800.0)
    glint = sine_sweep(t, 660.0, 1980.0, 1.35) * (rise**1.2) * 0.45
    return finalize(cathedral_reverb(0.65 * suction + 0.6 * hum + 0.45 * glint, 0.38, 0.25))


def ability_overdrive_slash() -> np.ndarray:
    """Sharp dimensional rift cut: metallic snap + spatial tear + bright harmonic tail."""
    t = time_grid(0.46)
    rng = rng_for("ability-overdrive-slash.ogg")
    tear = swept_noise(t, rng, 5600.0, 620.0, 0.45) * env_exp(t, 0.003, 0.13)
    blade = modal_ring(t, [1680.0, 2640.0, 4120.0, 5400.0], [0.22, 0.16, 0.11, 0.07], [0.55, 0.42, 0.3, 0.18])
    rift = sub_impact(t, 260.0, 48.0, 0.11)
    return finalize(cathedral_reverb(soft_clip(0.85 * tear + 0.75 * blade + 0.65 * rift, 1.6), 0.4, 0.24))


def ability_taunt() -> np.ndarray:
    """Rugido: primal acoustic war-cry + deep outward pressure boom."""
    t = time_grid(0.80)
    rng = rng_for("ability-taunt.ogg")
    roar = formant_voice(
        t,
        rng,
        142.0,
        74.0,
        [(360.0, 180.0, 1.0), (880.0, 340.0, 0.85), (2150.0, 750.0, 0.5)],
        breath=0.45,
    ) * env_ad(t, 0.035, 1.35)
    boom = sub_impact(t, 125.0, 32.0, 0.26)
    wave = swept_noise(t, rng, 1800.0, 240.0, 0.55) * env_exp(t, 0.015, 0.24)
    return finalize(cathedral_reverb(soft_clip(1.05 * roar + 0.9 * boom + 0.45 * wave, 1.9), 0.48, 0.28))


def ability_bulwark() -> np.ndarray:
    """Coraza: tempered bronze plates locking around the body + anvil resonance."""
    t = time_grid(0.58)
    rng = rng_for("ability-bulwark.ogg")
    out = np.zeros_like(t)
    # 3 staggered bronze plate latches culminating in a heavy forge resonance.
    for i, onset in enumerate([0.0, 0.055, 0.11]):
        seg = time_grid(0.38)
        f_base = 240.0 + i * 55.0
        plate = modal_ring(
            seg,
            [f_base, f_base * 1.62, f_base * 2.48, f_base * 3.71],
            [0.22, 0.16, 0.11, 0.06],
            [0.6, 0.48, 0.32, 0.18],
        )
        clack = bandpass(rng.standard_normal(len(seg)), 1100.0, 4200.0) * env_exp(seg, 0.001, 0.018)
        place_event(out, plate + 0.4 * clack, onset, 0.72 + i * 0.14)
    anvil = sub_impact(t, 130.0, 52.0, 0.16)
    return finalize(cathedral_reverb(soft_clip(out + 0.65 * anvil, 1.35), 0.4, 0.24))


def ability_vortex() -> np.ndarray:
    """Vórtice: twin counter-spinning scythe blades whistling rapidly through air."""
    t = time_grid(0.54)
    rng = rng_for("ability-vortex.ogg")
    # 16 Hz rhythmic blade chop modulation over a sweeping metallic wind.
    chop = 0.55 + 0.45 * np.sin(2.0 * math.pi * 16.5 * t)
    whirl = swept_noise(t, rng, 1100.0, 2800.0, 0.45) * chop * env_ad(t, 0.03, 1.5)
    whistle = sine_sweep(t, 640.0, 1280.0, 0.85) * chop * env_ad(t, 0.025, 1.8) * 0.35
    steel = modal_ring(t, [1920.0, 3120.0], [0.16, 0.11], [0.28, 0.18]) * chop
    return finalize(0.95 * whirl + 0.45 * whistle + 0.45 * steel)


def ability_sanctuary() -> np.ndarray:
    """Santuario: warm cathedral stained-glass holy chord + shimmering harmonic bloom."""
    t = time_grid(0.88)
    rng = rng_for("ability-sanctuary.ogg")
    # D major / Lydian cathedral fifth + octave + ninth bloom (D4, A4, D5, F#5, A5).
    notes = [293.66, 440.0, 587.33, 739.99, 880.0, 1174.66]
    chord = np.zeros_like(t)
    for i, f in enumerate(notes):
        vib = 1.0 + 0.004 * np.sin(2.0 * math.pi * (4.2 + i * 0.5) * t)
        ph = 2.0 * math.pi * np.cumsum(np.full_like(t, f) * vib) / SR
        w = (0.7 * np.sin(ph) + 0.22 * np.sin(2.0 * ph) + 0.08 * np.sin(3.0 * ph))
        chord += w * env_ad(t, 0.055 + i * 0.015, 1.55) / (1.0 + i * 0.28)
    air = bandpass(rng.standard_normal(len(t)), 2400.0, 6800.0) * env_ad(t, 0.08, 2.0) * 0.18
    return finalize(cathedral_reverb(0.9 * chord + air, 0.55, 0.36))


def ability_barrier() -> np.ndarray:
    """Barrera: crystalline stained-glass cathedral dome snapping into place."""
    t = time_grid(0.68)
    rng = rng_for("ability-barrier.ogg")
    crystal = modal_ring(
        t,
        [523.25, 783.99, 1046.5, 1567.98, 2093.0, 3135.96],
        [0.42, 0.36, 0.30, 0.22, 0.16, 0.10],
        [0.42, 0.45, 0.40, 0.32, 0.24, 0.15],
        attack=0.012,
    )
    seal = sine_sweep(t, 165.0, 330.0, 0.7) * env_ad(t, 0.03, 1.7) * 0.5
    facets = glass_shards(0.68, rng, count=10, spread=0.14, base_freq=2800.0) * 0.38
    return finalize(cathedral_reverb(crystal + seal + facets, 0.5, 0.32))


def ability_barrier_hit() -> np.ndarray:
    """Barrera absorbing a blow on its stained-glass facets."""
    t = time_grid(0.32)
    rng = rng_for("ability-barrier-hit.ogg")
    ring = modal_ring(t, [1480.0, 2240.0, 3410.0, 4820.0], [0.16, 0.12, 0.08, 0.05], [0.55, 0.45, 0.32, 0.2])
    crackle = glass_shards(0.32, rng, count=7, spread=0.07, base_freq=3200.0) * 0.45
    thump = sub_impact(t, 180.0, 75.0, 0.055) * 0.35
    return finalize(cathedral_reverb(ring + crackle + thump, 0.35, 0.22))


def ability_barrier_break() -> np.ndarray:
    """Barrera shattering into cascading cathedral stained-glass shards."""
    t = time_grid(0.76)
    rng = rng_for("ability-barrier-break.ogg")
    shatter = glass_shards(0.76, rng, count=36, spread=0.34, base_freq=2100.0)
    collapse = sub_impact(t, 145.0, 32.0, 0.22)
    burst = highpass(rng.standard_normal(len(t)), 2600.0) * env_exp(t, 0.002, 0.09) * 0.55
    return finalize(cathedral_reverb(soft_clip(1.0 * shatter + 0.8 * collapse + burst, 1.35), 0.45, 0.28))


def ability_shockwave() -> np.ndarray:
    """Repulsión / Descarga: sky thunderbolt crack + crackling arc + radial shockwave."""
    t = time_grid(0.72)
    rng = rng_for("ability-shockwave.ogg")
    bolt = highpass(rng.standard_normal(len(t)), 2400.0) * env_exp(t, 0.001, 0.045)
    thunder = lowpass(rng.standard_normal(len(t)), 540.0) * env_exp(t, 0.012, 0.26)
    boom = sub_impact(t, 160.0, 28.0, 0.24)
    # Crackling electric arc sparks along the tail.
    arcs = np.zeros_like(t)
    for _ in range(14):
        pos = float(rng.uniform(0.01, 0.32))
        seg = time_grid(0.035)
        zap = bandpass(rng.standard_normal(len(seg)), 2800.0, 7600.0) * env_exp(seg, 0.0006, 0.01)
        place_event(arcs, zap, pos, float(rng.uniform(0.35, 0.85)))
    return finalize(cathedral_reverb(soft_clip(0.9 * bolt + 0.95 * thunder + 1.0 * boom + 0.65 * arcs, 1.75), 0.45, 0.26))


def ability_light_lance() -> np.ndarray:
    """Lanza de Luz: a bright bell strike thrown forward on a rush of air."""
    t = time_grid(0.62)
    rng = rng_for("ability-light-lance.ogg")
    bell = modal_ring(
        t,
        [1174.66, 1760.0, 2349.32, 3520.0, 4698.63],
        [0.26, 0.20, 0.15, 0.10, 0.06],
        [0.55, 0.48, 0.36, 0.22, 0.12],
        attack=0.003,
        pitch_bend=1.06,
    )
    throw = swept_noise(t, rng, 900.0, 5200.0, 0.45) * env_ad(t, 0.02, 3.2)
    body = sub_impact(t, 240.0, 80.0, 0.07)
    return finalize(cathedral_reverb(0.85 * bell + 0.7 * throw + 0.4 * body, 0.42, 0.26))


def ability_frost_seal() -> np.ndarray:
    """Sello de Escarcha: ice crackling out across the floor, settling into a low hum."""
    t = time_grid(0.92)
    rng = rng_for("ability-frost-seal.ogg")
    palms = sub_impact(t, 150.0, 48.0, 0.11)
    shards = glass_shards(0.92, rng, count=18, spread=0.3, base_freq=2600.0)
    crackle = np.zeros_like(t)
    for _ in range(22):
        pos = float(rng.uniform(0.01, 0.42))
        seg = time_grid(0.03)
        snap = bandpass(rng.standard_normal(len(seg)), 1800.0, 6200.0) * env_exp(seg, 0.0006, 0.006)
        place_event(crackle, snap, pos, float(rng.uniform(0.3, 0.8)))
    # The hum rises while the crackle dies away, so the zone sounds like it stays.
    hum = modal_ring(t, [98.0, 147.0, 196.0], [0.7, 0.6, 0.45], [0.6, 0.4, 0.22], attack=0.22)
    return finalize(cathedral_reverb(0.65 * palms + 0.55 * shards + 0.7 * crackle + 0.6 * hum, 0.42, 0.26))


def ability_plague_scythe() -> np.ndarray:
    """Guadaña de Peste: a heavy, wet swish with drops falling behind the blade."""
    t = time_grid(0.58)
    rng = rng_for("ability-plague-scythe.ogg")
    swish = swept_noise(t, rng, 2100.0, 260.0, 0.6) * env_ad(t, 0.07, 2.2)
    weight = sub_impact(t, 120.0, 40.0, 0.14)
    # Slow gurgle under the swing: low noise opened and closed at an uneven rate.
    gurgle = 0.5 + 0.5 * np.sin(2.0 * math.pi * (19.0 * t + 9.0 * t**2))
    wet = bandpass(rng.standard_normal(len(t)), 180.0, 760.0) * gurgle * env_ad(t, 0.05, 1.7)
    drops = np.zeros_like(t)
    for _ in range(7):
        pos = float(rng.uniform(0.16, 0.46))
        seg = time_grid(0.05)
        f = float(rng.uniform(420.0, 760.0))
        place_event(drops, sine_sweep(seg, f, f * 1.9, 0.6) * env_exp(seg, 0.002, 0.012), pos, 0.6)
    return finalize(soft_clip(0.95 * swish + 0.7 * weight + 0.6 * wet + 0.4 * drops, 1.5))


PLAYER_RECIPES = {
    "player-double-jump.ogg": player_double_jump,
    "player-hurt.ogg": player_hurt,
    "player-stunned.ogg": player_stunned,
    "ability-stinger.ogg": ability_stinger,
    "ability-overdrive-charge.ogg": ability_overdrive_charge,
    "ability-overdrive-slash.ogg": ability_overdrive_slash,
    "ability-taunt.ogg": ability_taunt,
    "ability-bulwark.ogg": ability_bulwark,
    "ability-vortex.ogg": ability_vortex,
    "ability-sanctuary.ogg": ability_sanctuary,
    "ability-barrier.ogg": ability_barrier,
    "ability-barrier-hit.ogg": ability_barrier_hit,
    "ability-barrier-break.ogg": ability_barrier_break,
    "ability-shockwave.ogg": ability_shockwave,
    "ability-light-lance.ogg": ability_light_lance,
    "ability-frost-seal.ogg": ability_frost_seal,
    "ability-plague-scythe.ogg": ability_plague_scythe,
}
