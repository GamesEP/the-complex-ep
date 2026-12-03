"""
Part 2C — Boss SFX recipes for Oh, My, Gon, and two-phase OhMyGon.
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


def boss_oh_entry() -> np.ndarray:
    """Oh — Titán de la Forja: cavernous bronze warhorn + anvil strike + furnace rumble."""
    t = time_grid(1.35)
    rng = rng_for("boss-oh-entry.ogg")
    horn = saw_sweep(t, 73.42, 65.41, harmonics=10) * env_ad(t, 0.14, 1.35)
    horn = lowpass(horn, 780.0)
    anvil = modal_ring(t, [196.0, 392.0, 612.0, 965.0], [0.65, 0.45, 0.28, 0.15], [0.55, 0.4, 0.25, 0.14])
    rumble = lowpass(rng.standard_normal(len(t)), 160.0) * env_ad(t, 0.08, 1.5) * 0.65
    return finalize(cathedral_reverb(soft_clip(1.0 * horn + 0.65 * anvil + rumble, 1.75), 0.62, 0.36))


def boss_my_entry() -> np.ndarray:
    """My — La Hoja Espectral: icy spectral unsheath + echoing cathedral bell."""
    t = time_grid(1.18)
    rng = rng_for("boss-my-entry.ogg")
    unsheath = swept_noise(t, rng, 1100.0, 5400.0, 0.35) * env_ad(t, 0.06, 1.8)
    bell = modal_ring(
        t,
        [493.88, 987.77, 1480.0, 2217.46],
        [0.85, 0.62, 0.42, 0.24],
        [0.52, 0.42, 0.28, 0.16],
        attack=0.015,
    )
    shimmer = sine_sweep(t, 1480.0, 987.77, 0.9) * env_ad(t, 0.08, 1.6) * 0.32
    return finalize(cathedral_reverb(0.75 * unsheath + 0.85 * bell + shimmer, 0.6, 0.38))


def boss_gon_entry() -> np.ndarray:
    """Gon — Señor de la Plaga: ominous funeral bell toll + sub-bass toxic dread."""
    t = time_grid(1.32)
    rng = rng_for("boss-gon-entry.ogg")
    toll = modal_ring(
        t,
        [110.0, 164.81, 220.0, 311.13, 440.0],
        [0.95, 0.72, 0.55, 0.36, 0.22],
        [0.62, 0.48, 0.36, 0.24, 0.14],
        attack=0.008,
    )
    dread = sub_impact(t, 92.0, 28.0, 0.55)
    miasma = bandpass(rng.standard_normal(len(t)), 180.0, 920.0) * env_ad(t, 0.18, 1.4) * 0.45
    return finalize(cathedral_reverb(soft_clip(0.95 * toll + 0.85 * dread + miasma, 1.5), 0.62, 0.38))


def boss_ohmygon_entry() -> np.ndarray:
    """OhMyGon — Soberano Profano: tri-motif arrival combining forge horn, bell, and thunder."""
    t = time_grid(1.65)
    rng = rng_for("boss-ohmygon-entry.ogg")
    horn = lowpass(saw_sweep(t, 65.41, 55.0, harmonics=12), 920.0) * env_ad(t, 0.16, 1.2)
    shriek = formant_voice(t, rng, 340.0, 210.0, [(880.0, 240.0, 0.75), (2200.0, 520.0, 0.5)], breath=0.25) * env_ad(
        t, 0.12, 1.5
    )
    thunder = sub_impact(t, 130.0, 26.0, 0.48)
    bell = modal_ring(t, [146.83, 293.66, 622.25, 1174.66], [0.9, 0.65, 0.4, 0.22], [0.45, 0.35, 0.25, 0.15])
    return finalize(cathedral_reverb(soft_clip(0.9 * horn + 0.55 * shriek + 0.9 * thunder + 0.65 * bell, 1.85), 0.65, 0.4))


def boss_phase_shift() -> np.ndarray:
    """OhMyGon Phase 2 shift: brief vacuum inhale -> catastrophic eruption + dissonant organ."""
    t = time_grid(1.50)
    rng = rng_for("boss-phase-shift.ogg")
    out = np.zeros_like(t)
    # 0.00..0.38 s vacuum inhale
    ti = time_grid(0.38)
    inhale = swept_noise(ti, rng, 220.0, 3200.0, 0.4) * (np.clip(ti / 0.38, 0.0, 1.0) ** 1.6)
    place_event(out, inhale, 0.0, 0.75)
    # 0.36..1.50 s apocalyptic eruption
    te = time_grid(1.14)
    boom = sub_impact(te, 155.0, 24.0, 0.42)
    crack = highpass(rng.standard_normal(len(te)), 2200.0) * env_exp(te, 0.002, 0.08) * 0.65
    organ = np.zeros_like(te)
    for f in [73.42, 110.0, 155.56, 220.0, 311.13]:  # D-A-Eb tritone dread chord
        organ += np.sin(2.0 * math.pi * f * te) * 0.22
    organ = soft_clip(organ, 1.6) * env_ad(te, 0.04, 1.4)
    place_event(out, boom + crack + 0.75 * organ, 0.36, 1.0)
    return finalize(cathedral_reverb(soft_clip(out, 1.8), 0.6, 0.36))


def boss_oh_cone_windup() -> np.ndarray:
    t = time_grid(0.78)
    rng = rng_for("boss-oh-cone-windup.ogg")
    rise = np.clip(t / 0.78, 0.0, 1.0)
    furnace = swept_noise(t, rng, 220.0, 1150.0, 0.5) * (0.3 + 0.7 * rise)
    creak = saw_sweep(t, 68.0, 132.0, harmonics=6) * rise * 0.55
    return finalize(soft_clip(0.8 * furnace + lowpass(creak, 520.0), 1.5))


def boss_oh_cone_smash() -> np.ndarray:
    t = time_grid(0.88)
    rng = rng_for("boss-oh-cone-smash.ogg")
    boom = sub_impact(t, 135.0, 24.0, 0.32)
    anvil = modal_ring(t, [185.0, 345.0, 620.0, 1080.0], [0.35, 0.24, 0.14, 0.08], [0.55, 0.4, 0.25, 0.15])
    fire = lowpass(rng.standard_normal(len(t)), 1400.0) * env_exp(t, 0.004, 0.26)
    return finalize(cathedral_reverb(soft_clip(1.05 * boom + 0.6 * anvil + 0.75 * fire, 1.95), 0.5, 0.3))


def boss_oh_leap_launch() -> np.ndarray:
    t = time_grid(0.52)
    rng = rng_for("boss-oh-leap-launch.ogg")
    propel = sub_impact(t, 115.0, 42.0, 0.16)
    rush = swept_noise(t, rng, 320.0, 1450.0, 0.55) * env_ad(t, 0.03, 1.6)
    return finalize(soft_clip(0.95 * propel + 0.8 * rush, 1.6))


def boss_oh_leap_land() -> np.ndarray:
    t = time_grid(0.96)
    rng = rng_for("boss-oh-leap-land.ogg")
    crater = sub_impact(t, 120.0, 22.0, 0.38)
    shock = lowpass(rng.standard_normal(len(t)), 920.0) * env_exp(t, 0.003, 0.28)
    debris = np.zeros_like(t)
    for _ in range(22):
        pos = float(rng.uniform(0.04, 0.58))
        seg = time_grid(0.07)
        rock = bandpass(rng.standard_normal(len(seg)), 420.0, 2600.0) * env_exp(seg, 0.001, 0.026)
        place_event(debris, rock, pos, float(rng.uniform(0.25, 0.65)))
    return finalize(cathedral_reverb(soft_clip(1.1 * crater + 0.8 * shock + 0.55 * debris, 2.0), 0.55, 0.32))


def boss_oh_nova_charge() -> np.ndarray:
    t = time_grid(0.98)
    rng = rng_for("boss-oh-nova-charge.ogg")
    rise = np.clip(t / 0.98, 0.0, 1.0) ** 1.3
    core = lowpass(saw_sweep(t, 92.0, 320.0, harmonics=8), 1600.0) * rise
    roar = swept_noise(t, rng, 280.0, 2400.0, 0.45) * rise * 0.7
    return finalize(cathedral_reverb(0.85 * core + roar, 0.42, 0.25))


def boss_oh_nova_fire() -> np.ndarray:
    t = time_grid(0.56)
    rng = rng_for("boss-oh-nova-fire.ogg")
    pulse = sub_impact(t, 190.0, 44.0, 0.18)
    ember = swept_noise(t, rng, 2600.0, 460.0, 0.48) * env_exp(t, 0.005, 0.18)
    ring = modal_ring(t, [440.0, 880.0, 1320.0], [0.2, 0.14, 0.09], [0.4, 0.28, 0.16])
    return finalize(cathedral_reverb(soft_clip(0.9 * pulse + 0.75 * ember + 0.45 * ring, 1.6), 0.42, 0.25))


def boss_my_dash_windup() -> np.ndarray:
    t = time_grid(0.56)
    rng = rng_for("boss-my-dash-windup.ogg")
    rise = np.clip(t / 0.56, 0.0, 1.0) ** 1.25
    whistle = sine_sweep(t, 1180.0, 3100.0, 1.15) * rise * 0.55
    crystal = modal_ring(t, [1980.0, 3120.0, 4480.0], [0.25, 0.18, 0.11], [0.42, 0.3, 0.18]) * (0.25 + 0.75 * rise)
    air = swept_noise(t, rng, 1600.0, 5200.0, 0.35) * rise * 0.45
    return finalize(cathedral_reverb(whistle + crystal + air, 0.38, 0.24))


def boss_my_dash() -> np.ndarray:
    t = time_grid(0.32)
    rng = rng_for("boss-my-dash.ogg")
    whip = swept_noise(t, rng, 5200.0, 680.0, 0.42) * env_exp(t, 0.002, 0.09)
    blade = modal_ring(t, [1860.0, 2940.0, 4320.0], [0.14, 0.1, 0.06], [0.48, 0.34, 0.22])
    snap = highpass(rng.standard_normal(len(t)), 3400.0) * env_exp(t, 0.001, 0.018) * 0.45
    return finalize(cathedral_reverb(0.85 * whip + 0.65 * blade + snap, 0.35, 0.2))


def boss_my_sweep_charge() -> np.ndarray:
    t = time_grid(0.84)
    rng = rng_for("boss-my-sweep-charge.ogg")
    rise = np.clip(t / 0.84, 0.0, 1.0) ** 1.2
    choir = formant_voice(
        t, rng, 392.0, 587.33, [(820.0, 220.0, 0.85), (1950.0, 380.0, 0.65)], breath=0.18
    ) * rise
    beam = sine_sweep(t, 784.0, 2350.0, 1.2) * rise * 0.45
    return finalize(cathedral_reverb(0.8 * choir + beam, 0.48, 0.32))


def boss_my_sweep() -> np.ndarray:
    t = time_grid(0.78)
    rng = rng_for("boss-my-sweep.ogg")
    arc = swept_noise(t, rng, 4600.0, 620.0, 0.42) * env_ad(t, 0.025, 1.45)
    laser = saw_sweep(t, 920.0, 310.0, harmonics=8) * env_ad(t, 0.02, 1.5)
    laser = bandpass(laser, 260.0, 5200.0)
    shing = modal_ring(t, [1480.0, 2460.0, 3920.0], [0.35, 0.24, 0.14], [0.45, 0.34, 0.2])
    return finalize(cathedral_reverb(soft_clip(0.8 * arc + 0.75 * laser + 0.6 * shing, 1.55), 0.48, 0.3))


def boss_my_blades() -> np.ndarray:
    t = time_grid(0.44)
    rng = rng_for("boss-my-blades.ogg")
    out = np.zeros_like(t)
    for i, onset in enumerate([0.0, 0.04, 0.08, 0.12]):
        seg = time_grid(0.24)
        f = 1650.0 + i * 240.0
        shing = modal_ring(seg, [f, f * 1.58], [0.11, 0.07], [0.5, 0.32])
        whoosh = swept_noise(seg, rng, 4200.0, 1200.0, 0.4) * env_exp(seg, 0.002, 0.06)
        place_event(out, shing + 0.65 * whoosh, onset, 0.72)
    return finalize(cathedral_reverb(out, 0.36, 0.22))


def boss_gon_gravity_charge() -> np.ndarray:
    t = time_grid(0.88)
    rng = rng_for("boss-gon-gravity-charge.ogg")
    rise = np.clip(t / 0.88, 0.0, 1.0)
    wob = 1.0 + 0.14 * np.sin(2.0 * math.pi * (3.5 + 5.0 * rise) * t)
    f_curve = (120.0 - 62.0 * rise) * wob
    ph = 2.0 * math.pi * np.cumsum(f_curve) / SR
    vortex = np.sin(ph) + 0.45 * np.sin(2.0 * ph)
    pull = swept_noise(t, rng, 180.0, 980.0, 0.45) * rise * 0.55
    return finalize(cathedral_reverb(soft_clip(0.85 * vortex * (0.3 + 0.7 * rise) + pull, 1.45), 0.48, 0.28))


def boss_gon_gravity_start() -> np.ndarray:
    t = time_grid(1.25)
    rng = rng_for("boss-gon-gravity-start.ogg")
    swirl = 0.65 + 0.35 * np.sin(2.0 * math.pi * 4.5 * t)
    drone = (np.sin(2.0 * math.pi * 62.0 * t) + 0.5 * np.sin(2.0 * math.pi * 93.0 * t)) * swirl * env_ad(t, 0.12, 1.2)
    wind = bandpass(rng.standard_normal(len(t)), 140.0, 720.0) * swirl * env_ad(t, 0.15, 1.3) * 0.65
    return finalize(cathedral_reverb(0.85 * drone + wind, 0.52, 0.32))


def boss_gon_gravity_blast() -> np.ndarray:
    t = time_grid(0.88)
    rng = rng_for("boss-gon-gravity-blast.ogg")
    out = np.zeros_like(t)
    # 0.00..0.10 s implosion pinch -> 0.08..0.88 s toxic gravity blast
    ti = time_grid(0.11)
    pinch = sine_sweep(ti, 420.0, 95.0, 0.7) * env_ad(ti, 0.015, 1.6)
    place_event(out, pinch, 0.0, 0.7)
    tb = time_grid(0.80)
    boom = sub_impact(tb, 140.0, 24.0, 0.32)
    acid = swept_noise(tb, rng, 2800.0, 320.0, 0.52) * env_exp(tb, 0.004, 0.25)
    place_event(out, boom + 0.8 * acid, 0.08, 1.0)
    return finalize(cathedral_reverb(soft_clip(out, 1.85), 0.52, 0.3))


def boss_gon_shock_ring() -> np.ndarray:
    t = time_grid(0.68)
    rng = rng_for("boss-gon-shock-ring.ogg")
    drum = sub_impact(t, 118.0, 32.0, 0.24)
    tremor = lowpass(rng.standard_normal(len(t)), 360.0) * env_exp(t, 0.008, 0.26)
    sweep = swept_noise(t, rng, 720.0, 180.0, 0.5) * env_exp(t, 0.01, 0.24) * 0.6
    return finalize(cathedral_reverb(soft_clip(1.0 * drum + 0.75 * tremor + sweep, 1.75), 0.45, 0.26))


BOSS_RECIPES = {
    "boss-oh-entry.ogg": boss_oh_entry,
    "boss-my-entry.ogg": boss_my_entry,
    "boss-gon-entry.ogg": boss_gon_entry,
    "boss-ohmygon-entry.ogg": boss_ohmygon_entry,
    "boss-phase-shift.ogg": boss_phase_shift,
    "boss-oh-cone-windup.ogg": boss_oh_cone_windup,
    "boss-oh-cone-smash.ogg": boss_oh_cone_smash,
    "boss-oh-leap-launch.ogg": boss_oh_leap_launch,
    "boss-oh-leap-land.ogg": boss_oh_leap_land,
    "boss-oh-nova-charge.ogg": boss_oh_nova_charge,
    "boss-oh-nova-fire.ogg": boss_oh_nova_fire,
    "boss-my-dash-windup.ogg": boss_my_dash_windup,
    "boss-my-dash.ogg": boss_my_dash,
    "boss-my-sweep-charge.ogg": boss_my_sweep_charge,
    "boss-my-sweep.ogg": boss_my_sweep,
    "boss-my-blades.ogg": boss_my_blades,
    "boss-gon-gravity-charge.ogg": boss_gon_gravity_charge,
    "boss-gon-gravity-start.ogg": boss_gon_gravity_start,
    "boss-gon-gravity-blast.ogg": boss_gon_gravity_blast,
    "boss-gon-shock-ring.ogg": boss_gon_shock_ring,
}
