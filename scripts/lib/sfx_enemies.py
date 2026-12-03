"""
Part 2B — Enemy weapon variants, specialists, and 5 Gothic enemy SFX recipes.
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
    saw_sweep,
    sine_sweep,
    soft_clip,
    sub_impact,
    swept_noise,
    time_grid,
)


def enemy_spin() -> np.ndarray:
    t = time_grid(0.68)
    rng = rng_for("enemy-spin.ogg")
    chop = 0.55 + 0.45 * np.sin(2.0 * math.pi * 11.5 * t)
    wind = swept_noise(t, rng, 650.0, 1650.0, 0.5) * chop * env_ad(t, 0.04, 1.4)
    steel = modal_ring(t, [920.0, 1580.0, 2410.0], [0.3, 0.22, 0.14], [0.35, 0.25, 0.16]) * chop
    return finalize(0.95 * wind + 0.5 * steel)


def enemy_phantom_charge() -> np.ndarray:
    t = time_grid(0.48)
    rng = rng_for("enemy-phantom-charge.ogg")
    rise = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0) ** 1.3
    blade = sine_sweep(t, 920.0, 2850.0, 1.2) * rise * 0.55
    shing = modal_ring(t, [2140.0, 3480.0], [0.22, 0.15], [0.4, 0.28]) * (0.3 + 0.7 * rise)
    air = swept_noise(t, rng, 1200.0, 4600.0, 0.35) * rise * 0.55
    return finalize(cathedral_reverb(blade + shing + air, 0.35, 0.2))


def enemy_phantom_hop() -> np.ndarray:
    t = time_grid(0.24)
    rng = rng_for("enemy-phantom-hop.ogg")
    zip_n = swept_noise(t, rng, 3400.0, 520.0, 0.4) * env_ad(t, 0.012, 1.9)
    chime = sine_sweep(t, 1650.0, 740.0, 0.8) * env_exp(t, 0.002, 0.06) * 0.42
    return finalize(0.85 * zip_n + chime)


def enemy_slam_windup() -> np.ndarray:
    t = time_grid(0.62)
    rng = rng_for("enemy-slam-windup.ogg")
    rise = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0)
    groan = saw_sweep(t, 78.0, 148.0, harmonics=6) * (0.25 + 0.75 * rise)
    groan = lowpass(groan, 620.0)
    hoist = swept_noise(t, rng, 260.0, 920.0, 0.5) * env_ad(t, 0.18, 1.3) * 0.55
    return finalize(soft_clip(0.85 * groan + hoist, 1.4))


def enemy_slam_impact() -> np.ndarray:
    t = time_grid(0.76)
    rng = rng_for("enemy-slam-impact.ogg")
    boom = sub_impact(t, 128.0, 28.0, 0.24)
    crack = bandpass(rng.standard_normal(len(t)), 350.0, 2400.0) * env_exp(t, 0.002, 0.11)
    rubble = np.zeros_like(t)
    for _ in range(16):
        onset = float(rng.uniform(0.03, 0.42))
        seg = time_grid(0.06)
        rock = bandpass(rng.standard_normal(len(seg)), 500.0, 2800.0) * env_exp(seg, 0.001, 0.022)
        place_event(rubble, rock, onset, float(rng.uniform(0.25, 0.65)))
    return finalize(cathedral_reverb(soft_clip(1.0 * boom + 0.75 * crack + 0.5 * rubble, 1.8), 0.45, 0.26))


def enemy_axe_throw() -> np.ndarray:
    t = time_grid(0.42)
    rng = rng_for("enemy-axe-throw.ogg")
    chop = 0.5 + 0.5 * np.sin(2.0 * math.pi * 13.0 * t)
    whoosh = swept_noise(t, rng, 820.0, 340.0, 0.55) * chop * env_ad(t, 0.018, 1.6)
    heft = sub_impact(t, 165.0, 62.0, 0.09) * 0.5
    return finalize(0.9 * whoosh + heft)


def enemy_axe_embed() -> np.ndarray:
    t = time_grid(0.34)
    rng = rng_for("enemy-axe-embed.ogg")
    thwack = sub_impact(t, 195.0, 58.0, 0.075)
    bite = modal_ring(t, [410.0, 690.0, 1180.0], [0.09, 0.06, 0.035], [0.55, 0.35, 0.2])
    chip = bandpass(rng.standard_normal(len(t)), 1400.0, 4800.0) * env_exp(t, 0.001, 0.025) * 0.5
    return finalize(soft_clip(0.85 * thwack + 0.65 * bite + chip, 1.5))


def enemy_axe_pickup() -> np.ndarray:
    t = time_grid(0.26)
    rng = rng_for("enemy-axe-pickup.ogg")
    yank = swept_noise(t, rng, 580.0, 2100.0, 0.45) * env_ad(t, 0.015, 2.0)
    clank = modal_ring(t, [740.0, 1320.0, 2180.0], [0.07, 0.045, 0.025], [0.45, 0.35, 0.2])
    return finalize(0.65 * yank + 0.65 * clank)


def enemy_shotgun_fire() -> np.ndarray:
    """Medieval blunderbuss boom: wide gunpowder blast + metallic shrapnel scatter."""
    t = time_grid(0.54)
    rng = rng_for("enemy-shotgun-fire.ogg")
    blast = lowpass(rng.standard_normal(len(t)), 980.0) * env_exp(t, 0.002, 0.14)
    crack = highpass(rng.standard_normal(len(t)), 1800.0) * env_exp(t, 0.001, 0.045)
    kick = sub_impact(t, 145.0, 34.0, 0.16)
    shrapnel = glass_shards(0.54, rng, count=8, spread=0.14, base_freq=1800.0) * 0.24
    return finalize(cathedral_reverb(soft_clip(0.95 * blast + 0.75 * crack + 0.9 * kick + shrapnel, 2.1), 0.42, 0.24))


def enemy_arcane_fire() -> np.ndarray:
    """Mago de Vitral: crystalline stained-glass arcane shard pew."""
    t = time_grid(0.36)
    rng = rng_for("enemy-arcane-fire.ogg")
    zap = sine_sweep(t, 2400.0, 580.0, 0.65) * env_exp(t, 0.002, 0.11)
    chime = modal_ring(t, [1560.0, 2340.0, 3510.0], [0.16, 0.12, 0.07], [0.45, 0.35, 0.22])
    spark = highpass(rng.standard_normal(len(t)), 3600.0) * env_exp(t, 0.001, 0.025) * 0.35
    return finalize(cathedral_reverb(0.75 * zap + 0.65 * chime + spark, 0.36, 0.22))


def enemy_minigun_fire() -> np.ndarray:
    """Artillero de Órgano: crisp mechanical brass organ-gun bark."""
    t = time_grid(0.22)
    rng = rng_for("enemy-minigun-fire.ogg")
    pop = sub_impact(t, 260.0, 72.0, 0.04)
    bark = bandpass(rng.standard_normal(len(t)), 700.0, 3400.0) * env_exp(t, 0.001, 0.036)
    brass = modal_ring(t, [620.0, 1240.0, 1860.0], [0.05, 0.035, 0.02], [0.4, 0.28, 0.18])
    return finalize(soft_clip(0.85 * pop + 0.8 * bark + 0.45 * brass, 1.9))


def enemy_beam_charge() -> np.ndarray:
    t = time_grid(1.22)
    rng = rng_for("enemy-beam-charge.ogg")
    rise = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0) ** 1.25
    pulse = 0.72 + 0.28 * np.sin(2.0 * math.pi * (5.0 + 11.0 * rise) * t)
    core = saw_sweep(t, 180.0, 820.0, harmonics=8) * rise * pulse
    core = bandpass(core, 180.0, 4200.0)
    whine = sine_sweep(t, 640.0, 2560.0, 1.2) * rise * 0.45
    hiss = swept_noise(t, rng, 600.0, 4800.0, 0.35) * rise * 0.35
    return finalize(cathedral_reverb(0.8 * core + whine + hiss, 0.35, 0.2))


def enemy_beam_fire() -> np.ndarray:
    t = time_grid(0.68)
    rng = rng_for("enemy-beam-fire.ogg")
    lance = saw_sweep(t, 760.0, 140.0, harmonics=9) * env_exp(t, 0.004, 0.22)
    lance = bandpass(lance, 120.0, 4800.0)
    crack = highpass(rng.standard_normal(len(t)), 2200.0) * env_exp(t, 0.001, 0.05)
    boom = sub_impact(t, 185.0, 38.0, 0.19)
    return finalize(cathedral_reverb(soft_clip(0.95 * lance + 0.65 * crack + 0.85 * boom, 1.85), 0.42, 0.25))


def enemy_evade() -> np.ndarray:
    t = time_grid(0.30)
    rng = rng_for("enemy-evade.ogg")
    cloak = swept_noise(t, rng, 1500.0, 420.0, 0.52) * env_ad(t, 0.02, 1.9)
    step = sub_impact(t, 160.0, 68.0, 0.045) * 0.42
    return finalize(0.9 * cloak + step)


def enemy_rush_impact() -> np.ndarray:
    t = time_grid(0.56)
    rng = rng_for("enemy-rush-impact.ogg")
    slam = sub_impact(t, 130.0, 30.0, 0.2)
    iron = modal_ring(t, [220.0, 390.0, 670.0], [0.14, 0.09, 0.05], [0.5, 0.36, 0.22])
    crunch = bandpass(rng.standard_normal(len(t)), 280.0, 1800.0) * env_exp(t, 0.002, 0.1)
    return finalize(soft_clip(1.0 * slam + 0.55 * iron + 0.7 * crunch, 2.0))


def enemy_area_launch() -> np.ndarray:
    """Artillero: hollow mortar tube thoomp + whistling shell ascent."""
    t = time_grid(0.48)
    rng = rng_for("enemy-area-launch.ogg")
    thoomp = sine_sweep(t, 195.0, 72.0, 0.45) * env_exp(t, 0.004, 0.12)
    tube = bandpass(rng.standard_normal(len(t)), 240.0, 950.0) * env_exp(t, 0.003, 0.075)
    whistle = sine_sweep(t, 520.0, 1240.0, 1.1) * env_ad(t, 0.06, 1.6) * 0.35
    return finalize(soft_clip(0.95 * thoomp + 0.6 * tube + whistle, 1.5))


def enemy_area_detonate() -> np.ndarray:
    """Artillero: caustic mortar splash + bubbling acid sizzle + heavy wet thud."""
    t = time_grid(0.68)
    rng = rng_for("enemy-area-detonate.ogg")
    thud = sub_impact(t, 135.0, 36.0, 0.18)
    splash = swept_noise(t, rng, 2800.0, 620.0, 0.5) * env_exp(t, 0.005, 0.22)
    sizzle = highpass(rng.standard_normal(len(t)), 3400.0) * env_ad(t, 0.03, 1.5) * 0.48
    bubbles = np.zeros_like(t)
    for _ in range(14):
        pos = float(rng.uniform(0.04, 0.48))
        seg = time_grid(0.055)
        f = float(rng.uniform(320.0, 920.0))
        pop = sine_sweep(seg, f, f * 1.75, 0.8) * env_ad(seg, 0.008, 2.2)
        place_event(bubbles, pop, pos, float(rng.uniform(0.25, 0.55)))
    return finalize(0.85 * thud + 0.8 * splash + sizzle + 0.55 * bubbles)


def enemy_contact_surge() -> np.ndarray:
    """Flagelante de Tormenta: erratic high-voltage coil overcharge hum."""
    t = time_grid(0.62)
    rng = rng_for("enemy-contact-surge.ogg")
    rise = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0)
    buzz = saw_sweep(t, 120.0, 260.0, harmonics=10) * (0.4 + 0.6 * rise)
    buzz = bandpass(buzz, 180.0, 3200.0)
    crackle = np.zeros_like(t)
    for _ in range(18):
        pos = float(rng.uniform(0.02, 0.54))
        seg = time_grid(0.03)
        arc = bandpass(rng.standard_normal(len(seg)), 2800.0, 7800.0) * env_exp(seg, 0.0005, 0.009)
        place_event(crackle, arc, pos, float(rng.uniform(0.35, 0.9)))
    return finalize(soft_clip(0.75 * buzz + 0.8 * crackle, 1.6))


def enemy_contact_zap() -> np.ndarray:
    """Flagelante de Tormenta: sharp stinging electric shock snap."""
    t = time_grid(0.28)
    rng = rng_for("enemy-contact-zap.ogg")
    snap = bandpass(rng.standard_normal(len(t)), 2400.0, 8200.0) * env_exp(t, 0.0006, 0.035)
    buzz = saw_sweep(t, 420.0, 140.0, harmonics=9) * env_exp(t, 0.001, 0.085) * 0.55
    return finalize(soft_clip(1.0 * snap + buzz, 1.8))


def enemy_preacher_charge() -> np.ndarray:
    """Predicador de Reliquias: eerie liturgical cathedral chant + swinging censer bell."""
    t = time_grid(0.82)
    rng = rng_for("enemy-preacher-charge.ogg")
    rise = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0)
    chant = formant_voice(
        t,
        rng,
        196.0,
        220.0,
        [(460.0, 140.0, 1.0), (1050.0, 220.0, 0.7), (2450.0, 420.0, 0.35)],
        breath=0.14,
    ) * (0.25 + 0.75 * rise)
    bell = modal_ring(t, [1174.66, 1760.0, 2637.0], [0.45, 0.32, 0.18], [0.32, 0.22, 0.12], attack=0.04)
    return finalize(cathedral_reverb(0.85 * chant + 0.5 * bell, 0.55, 0.35))


def enemy_preacher_buff() -> np.ndarray:
    """Predicador de Reliquias: dark-gold pipe organ relic blessing triad."""
    t = time_grid(0.74)
    # D minor / dark cathedral fifth (D3, A3, D4, F4, A4).
    notes = [146.83, 220.0, 293.66, 349.23, 440.0]
    organ = np.zeros_like(t)
    for i, f in enumerate(notes):
        ph = 2.0 * math.pi * f * t
        organ += (0.65 * np.sin(ph) + 0.25 * np.sin(2 * ph) + 0.1 * np.sin(3 * ph)) / (1.0 + i * 0.22)
    organ *= env_ad(t, 0.035, 1.6)
    chime = modal_ring(t, [880.0, 1318.5, 1760.0], [0.35, 0.25, 0.18], [0.3, 0.22, 0.14], attack=0.01)
    return finalize(cathedral_reverb(0.85 * organ + 0.5 * chime, 0.55, 0.36))


def enemy_relic_shield_break() -> np.ndarray:
    t = time_grid(0.42)
    rng = rng_for("enemy-relic-shield-break.ogg")
    shards = glass_shards(0.42, rng, count=18, spread=0.18, base_freq=2600.0)
    bell = modal_ring(t, [980.0, 1490.0], [0.16, 0.1], [0.4, 0.25], pitch_bend=0.88)
    return finalize(cathedral_reverb(0.9 * shards + 0.5 * bell, 0.4, 0.24))


def enemy_gargoyle_dive() -> np.ndarray:
    """Centinela Gárgola: stony screech + plunging aerodynamic wind rush."""
    t = time_grid(0.54)
    rng = rng_for("enemy-gargoyle-dive.ogg")
    rush = swept_noise(t, rng, 2800.0, 420.0, 0.45) * env_ad(t, 0.04, 1.4)
    screech = formant_voice(
        t,
        rng,
        680.0,
        360.0,
        [(1350.0, 320.0, 0.85), (2750.0, 580.0, 0.65)],
        breath=0.35,
    ) * env_ad(t, 0.025, 1.7)
    return finalize(cathedral_reverb(0.85 * rush + 0.65 * screech, 0.42, 0.25))


def enemy_gargoyle_impact() -> np.ndarray:
    """Centinela Gárgola: stone talons raking cathedral granite."""
    t = time_grid(0.44)
    rng = rng_for("enemy-gargoyle-impact.ogg")
    thud = sub_impact(t, 165.0, 44.0, 0.12)
    scrape = swept_noise(t, rng, 3600.0, 1200.0, 0.32) * env_exp(t, 0.004, 0.14)
    talons = modal_ring(t, [1180.0, 1940.0, 3050.0], [0.1, 0.07, 0.04], [0.4, 0.32, 0.22])
    return finalize(soft_clip(0.85 * thud + 0.85 * scrape + 0.45 * talons, 1.65))


def enemy_gargoyle_fire() -> np.ndarray:
    t = time_grid(0.26)
    rng = rng_for("enemy-gargoyle-fire.ogg")
    dart = swept_noise(t, rng, 4200.0, 1100.0, 0.4) * env_exp(t, 0.002, 0.065)
    snap = sine_sweep(t, 1480.0, 460.0, 0.65) * env_exp(t, 0.001, 0.045) * 0.5
    return finalize(0.85 * dart + snap)


def enemy_jailer_windup() -> np.ndarray:
    """Carcelero de Cadenas: heavy iron shackles rattling & coiling up."""
    t = time_grid(0.58)
    rng = rng_for("enemy-jailer-windup.ogg")
    rattle = chain_clinks(0.58, rng, count=22, start_s=0.0, span_s=0.46, bright=1.05)
    coil = swept_noise(t, rng, 420.0, 1600.0, 0.45) * np.clip(t / 0.58, 0.0, 1.0) * 0.35
    return finalize(cathedral_reverb(0.95 * rattle + coil, 0.35, 0.2))


def enemy_jailer_throw() -> np.ndarray:
    """Carcelero de Cadenas: whipping iron chain hurl."""
    t = time_grid(0.44)
    rng = rng_for("enemy-jailer-throw.ogg")
    whip = swept_noise(t, rng, 2600.0, 480.0, 0.48) * env_exp(t, 0.006, 0.14)
    clinks = chain_clinks(0.44, rng, count=14, start_s=0.0, span_s=0.32, bright=1.2)
    return finalize(soft_clip(0.8 * whip + 0.85 * clinks, 1.4))


def enemy_jailer_hook() -> np.ndarray:
    """Carcelero de Cadenas: brutal iron shackle clamp + taut chain yank."""
    t = time_grid(0.46)
    rng = rng_for("enemy-jailer-hook.ogg")
    clamp = sub_impact(t, 210.0, 56.0, 0.09)
    iron = modal_ring(t, [680.0, 1190.0, 2040.0, 3120.0], [0.16, 0.11, 0.07, 0.04], [0.6, 0.48, 0.35, 0.22])
    yank = chain_clinks(0.46, rng, count=10, start_s=0.04, span_s=0.28, bright=0.95) * 0.75
    return finalize(cathedral_reverb(soft_clip(0.8 * clamp + 0.75 * iron + yank, 1.6), 0.38, 0.22))


def enemy_inquisitor_vanish() -> np.ndarray:
    """Inquisidor Sombrío: dark-violet smoke poof + spectral whisper."""
    t = time_grid(0.38)
    rng = rng_for("enemy-inquisitor-vanish.ogg")
    poof = lowpass(rng.standard_normal(len(t)), 1400.0) * env_exp(t, 0.008, 0.13)
    whisper = swept_noise(t, rng, 2600.0, 540.0, 0.38) * env_ad(t, 0.03, 1.6)
    eerie = sine_sweep(t, 620.0, 260.0, 0.9) * env_exp(t, 0.01, 0.14) * 0.28
    return finalize(cathedral_reverb(0.75 * poof + 0.85 * whisper + eerie, 0.46, 0.28))


def enemy_inquisitor_slash() -> np.ndarray:
    """Inquisidor Sombrío: razor-fast twin-dagger ambush flick."""
    t = time_grid(0.26)
    rng = rng_for("enemy-inquisitor-slash.ogg")
    swish = swept_noise(t, rng, 4800.0, 1100.0, 0.42) * env_exp(t, 0.002, 0.07)
    edge = modal_ring(t, [2420.0, 3890.0], [0.09, 0.055], [0.45, 0.32])
    return finalize(0.9 * swish + 0.55 * edge)


def enemy_hound_bite() -> np.ndarray:
    """Sabueso Autómata: mechanical brass jaw snap + clockwork snarl."""
    t = time_grid(0.30)
    rng = rng_for("enemy-hound-bite.ogg")
    snap = bandpass(rng.standard_normal(len(t)), 1400.0, 5600.0) * env_exp(t, 0.001, 0.025)
    jaws = modal_ring(t, [540.0, 980.0, 1740.0], [0.06, 0.04, 0.022], [0.55, 0.42, 0.28])
    snarl = formant_voice(t, rng, 175.0, 110.0, [(420.0, 190.0, 0.8), (1120.0, 380.0, 0.65)], breath=0.4) * env_exp(
        t, 0.006, 0.09
    )
    return finalize(soft_clip(0.85 * snap + 0.65 * jaws + 0.75 * snarl, 1.85))


ENEMY_RECIPES = {
    "enemy-spin.ogg": enemy_spin,
    "enemy-phantom-charge.ogg": enemy_phantom_charge,
    "enemy-phantom-hop.ogg": enemy_phantom_hop,
    "enemy-slam-windup.ogg": enemy_slam_windup,
    "enemy-slam-impact.ogg": enemy_slam_impact,
    "enemy-axe-throw.ogg": enemy_axe_throw,
    "enemy-axe-embed.ogg": enemy_axe_embed,
    "enemy-axe-pickup.ogg": enemy_axe_pickup,
    "enemy-shotgun-fire.ogg": enemy_shotgun_fire,
    "enemy-arcane-fire.ogg": enemy_arcane_fire,
    "enemy-minigun-fire.ogg": enemy_minigun_fire,
    "enemy-beam-charge.ogg": enemy_beam_charge,
    "enemy-beam-fire.ogg": enemy_beam_fire,
    "enemy-evade.ogg": enemy_evade,
    "enemy-rush-impact.ogg": enemy_rush_impact,
    "enemy-area-launch.ogg": enemy_area_launch,
    "enemy-area-detonate.ogg": enemy_area_detonate,
    "enemy-contact-surge.ogg": enemy_contact_surge,
    "enemy-contact-zap.ogg": enemy_contact_zap,
    "enemy-preacher-charge.ogg": enemy_preacher_charge,
    "enemy-preacher-buff.ogg": enemy_preacher_buff,
    "enemy-relic-shield-break.ogg": enemy_relic_shield_break,
    "enemy-gargoyle-dive.ogg": enemy_gargoyle_dive,
    "enemy-gargoyle-impact.ogg": enemy_gargoyle_impact,
    "enemy-gargoyle-fire.ogg": enemy_gargoyle_fire,
    "enemy-jailer-windup.ogg": enemy_jailer_windup,
    "enemy-jailer-throw.ogg": enemy_jailer_throw,
    "enemy-jailer-hook.ogg": enemy_jailer_hook,
    "enemy-inquisitor-vanish.ogg": enemy_inquisitor_vanish,
    "enemy-inquisitor-slash.ogg": enemy_inquisitor_slash,
    "enemy-hound-bite.ogg": enemy_hound_bite,
}
