"""
Part 3 — Dedicated Run flow, Co-op Revive, and Hazard Arc UI SFX recipes (11 cues).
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


def door_open() -> np.ndarray:
    """Cathedral Blast Door unsealing: iron deadbolt clunk -> heavy stone slide -> emerald chime."""
    t = time_grid(1.06)
    rng = rng_for("door-open.ogg")
    out = np.zeros_like(t)

    # 0.00 s: heavy iron deadbolt clunk
    tb = time_grid(0.22)
    bolt = sub_impact(tb, 165.0, 48.0, 0.07) + modal_ring(
        tb, [380.0, 640.0, 1120.0], [0.09, 0.06, 0.035], [0.5, 0.35, 0.2]
    )
    place_event(out, bolt, 0.0, 0.85)

    # 0.08..0.88 s: heavy granite/hydraulic sliding rumble
    ts = time_grid(0.84)
    rumble = lowpass(rng.standard_normal(len(ts)), 320.0) * env_ad(ts, 0.12, 1.35)
    grind = swept_noise(ts, rng, 280.0, 680.0, 0.45) * env_ad(ts, 0.15, 1.5) * 0.48
    place_event(out, 0.85 * rumble + grind, 0.08, 0.85)

    # 0.18..1.04 s: warm cathedral room-cleared unlock fifth (D4 + A4 + D5)
    tc = time_grid(0.86)
    chime = modal_ring(
        tc,
        [293.66, 440.0, 587.33, 880.0],
        [0.48, 0.38, 0.32, 0.22],
        [0.36, 0.42, 0.34, 0.2],
        attack=0.02,
    )
    place_event(out, chime, 0.18, 0.72)
    return finalize(cathedral_reverb(soft_clip(out, 1.35), 0.48, 0.28))


def run_victory() -> np.ndarray:
    """Triumphant Gothic Cathedral Victory Fanfare: heroic organ chord + ascending bells."""
    t = time_grid(1.75)
    out = np.zeros_like(t)

    # Warm cathedral pipe-organ D-major fanfare pad (D3, A3, D4, F#4, A4, D5)
    organ_notes = [146.83, 220.0, 293.66, 369.99, 440.0, 587.33]
    organ = np.zeros_like(t)
    for i, f in enumerate(organ_notes):
        ph = 2.0 * math.pi * f * t
        voice = 0.65 * np.sin(ph) + 0.24 * np.sin(2 * ph) + 0.11 * np.sin(3 * ph)
        organ += voice * env_ad(t, 0.08 + i * 0.02, 1.35) / (1.0 + i * 0.22)
    out += 0.72 * organ

    # Ascending heroic bell arpeggio: D4 -> A4 -> D5 -> F#5 -> A5
    bell_seq = [(0.0, 587.33), (0.14, 880.0), (0.28, 1174.66), (0.44, 1479.98), (0.62, 1760.0)]
    for idx, (onset, freq) in enumerate(bell_seq):
        dur = max(1.75 - onset, 0.2)
        ts = time_grid(dur)
        bell = modal_ring(
            ts,
            [freq, freq * 2.0, freq * 3.0],
            [0.65, 0.38, 0.2],
            [0.52, 0.28, 0.14],
            attack=0.008,
        )
        place_event(out, bell, onset, 0.55 + idx * 0.08)

    return finalize(cathedral_reverb(out, 0.62, 0.38))


def run_defeat() -> np.ndarray:
    """Somber Fallen Cathedral Stinger: descending D-minor organ + funeral iron bell."""
    t = time_grid(1.58)
    out = np.zeros_like(t)

    # Heavy funeral church bell toll at 0.0 s (D3 fundamental with minor-third overtone)
    bell = modal_ring(
        t,
        [146.83, 174.61, 220.0, 293.66, 349.23],
        [1.15, 0.85, 0.65, 0.45, 0.28],
        [0.6, 0.44, 0.35, 0.22, 0.12],
        attack=0.01,
    )
    out += 0.85 * bell

    # Descending D-minor -> A/C# -> D2 dark organ cadence
    chords = [
        (0.05, 0.65, [146.83, 174.61, 220.0]),
        (0.52, 1.04, [110.0, 138.59, 164.81, 73.42]),
    ]
    for onset, dur, notes in chords:
        ts = time_grid(dur)
        c = np.zeros_like(ts)
        for f in notes:
            ph = 2.0 * math.pi * f * ts
            c += (0.65 * np.sin(ph) + 0.25 * np.sin(2 * ph)) / len(notes)
        c *= env_ad(ts, 0.07, 1.45)
        place_event(out, c, onset, 0.85)

    sub = sub_impact(t, 82.0, 28.0, 0.65) * 0.65
    return finalize(cathedral_reverb(soft_clip(out + sub, 1.3), 0.62, 0.38))


def player_downed() -> np.ndarray:
    """Co-op Downed Alert: double heartbeat sub-thump + distressed falling cathedral bell."""
    t = time_grid(0.74)
    out = np.zeros_like(t)

    # Lub-dub heartbeat impact (0.00 s and 0.16 s)
    for onset, gain in [(0.0, 0.95), (0.16, 0.72)]:
        th = time_grid(0.24)
        place_event(out, sub_impact(th, 115.0, 32.0, 0.095), onset, gain)

    # Urgent descending minor-second warning tone (F5 -> E5 -> C5)
    for onset, freq in [(0.02, 698.46), (0.18, 659.25), (0.34, 523.25)]:
        ts = time_grid(0.36)
        tone = modal_ring(ts, [freq, freq * 2.01], [0.22, 0.12], [0.5, 0.22], attack=0.006, pitch_bend=0.96)
        place_event(out, tone, onset, 0.58)

    return finalize(cathedral_reverb(soft_clip(out, 1.4), 0.45, 0.28))


def revive_channel() -> np.ndarray:
    """Warm ascending sanctuary pulse signaling the start of a 5 s ally revive channel."""
    t = time_grid(0.58)
    rng = rng_for("revive-channel.ogg")
    rise = np.clip(t / 0.58, 0.0, 1.0)
    warm = sine_sweep(t, 293.66, 440.0, 0.85) * env_ad(t, 0.08, 1.5) * 0.6
    fifth = sine_sweep(t, 440.0, 659.25, 0.85) * env_ad(t, 0.1, 1.6) * 0.45
    shimmer = modal_ring(t, [880.0, 1318.5], [0.3, 0.22], [0.28, 0.18], attack=0.03)
    air = bandpass(rng.standard_normal(len(t)), 1800.0, 5200.0) * (0.2 + 0.8 * rise) * env_ad(t, 0.1, 1.8) * 0.14
    return finalize(cathedral_reverb(warm + fifth + shimmer + air, 0.5, 0.32))


def player_revived() -> np.ndarray:
    """Uplifting Second-Wind restoration chime when an ally is revived."""
    t = time_grid(0.86)
    rng = rng_for("player-revived.ogg")
    out = np.zeros_like(t)
    # Crisp ascending D-major sparkle arpeggio (D4 -> F#4 -> A4 -> D5 -> A5)
    for idx, (onset, freq) in enumerate([(0.0, 587.33), (0.075, 739.99), (0.15, 880.0), (0.23, 1174.66), (0.31, 1760.0)]):
        ts = time_grid(max(0.86 - onset, 0.15))
        note = modal_ring(ts, [freq, freq * 2.0], [0.4, 0.22], [0.55, 0.25], attack=0.005)
        place_event(out, note, onset, 0.62 + idx * 0.06)
    swell = swept_noise(t, rng, 620.0, 3400.0, 0.45) * env_ad(t, 0.12, 1.8) * 0.28
    return finalize(cathedral_reverb(out + swell, 0.52, 0.34))


def ui_upgrade_pick() -> np.ndarray:
    """Crisp tactile upgrade confirmation snap + bright upward fifth."""
    t = time_grid(0.42)
    rng = rng_for("ui-upgrade-pick.ogg")
    out = np.zeros_like(t)
    # Tactile click transient
    tc = time_grid(0.05)
    click = bandpass(rng.standard_normal(len(tc)), 1800.0, 6200.0) * env_exp(tc, 0.0005, 0.01)
    place_event(out, click, 0.0, 0.5)
    # Bright ascending crystal fifth (A5 -> E6)
    n1 = modal_ring(time_grid(0.32), [880.0, 1760.0], [0.16, 0.09], [0.55, 0.25], attack=0.003)
    n2 = modal_ring(time_grid(0.34), [1318.51, 2637.02], [0.22, 0.12], [0.6, 0.28], attack=0.003)
    place_event(out, n1, 0.0, 0.78)
    place_event(out, n2, 0.07, 0.92)
    return finalize(cathedral_reverb(out, 0.32, 0.18))


def ui_click() -> np.ndarray:
    """Clean mechanical Hazard Arc actuator click (fast, crisp, unobtrusive)."""
    t = time_grid(0.095)
    rng = rng_for("ui-click.ogg")
    tick = bandpass(rng.standard_normal(len(t)), 1600.0, 5800.0) * env_exp(t, 0.0005, 0.009)
    body = modal_ring(t, [1180.0, 2450.0], [0.022, 0.012], [0.55, 0.3], attack=0.0006)
    return finalize(0.75 * tick + 0.85 * body, target_peak_db=-2.0, fade_out_s=0.01)


def ui_offer_open() -> np.ndarray:
    """Three rapid ticket unfurls + airy crystal shimmer when the 1-of-3 banner appears."""
    t = time_grid(0.36)
    rng = rng_for("ui-offer-open.ogg")
    out = np.zeros_like(t)
    for idx, (onset, freq) in enumerate([(0.0, 659.25), (0.055, 880.0), (0.11, 1174.66)]):
        ts = time_grid(0.22)
        flick = swept_noise(ts, rng, 1800.0, 4800.0, 0.4) * env_exp(ts, 0.002, 0.028) * 0.42
        chime = modal_ring(ts, [freq, freq * 2.0], [0.12, 0.06], [0.42, 0.18], attack=0.003)
        place_event(out, flick + chime, onset, 0.72 + idx * 0.1)
    return finalize(cathedral_reverb(out, 0.3, 0.18))


def ui_replace_mode() -> np.ndarray:
    """Two-step metallic slot-unlock prompt when entering 3-slot ability replacement."""
    t = time_grid(0.28)
    rng = rng_for("ui-replace-mode.ogg")
    out = np.zeros_like(t)
    for onset, freq in [(0.0, 987.77), (0.085, 783.99)]:
        ts = time_grid(0.18)
        latch = modal_ring(ts, [freq, freq * 1.5, freq * 2.4], [0.09, 0.06, 0.03], [0.52, 0.32, 0.16], attack=0.001)
        snap = highpass(rng.standard_normal(len(ts)), 3200.0) * env_exp(ts, 0.0005, 0.008) * 0.3
        place_event(out, latch + snap, onset, 0.85)
    return finalize(out, target_peak_db=-1.5)


def ui_invite() -> np.ndarray:
    """Friendly two-tone cathedral bell chime for an incoming co-op party invitation."""
    t = time_grid(0.52)
    out = np.zeros_like(t)
    for onset, freq, gain in [(0.0, 659.25, 0.78), (0.13, 987.77, 0.92)]:
        ts = time_grid(max(0.52 - onset, 0.18))
        bell = modal_ring(ts, [freq, freq * 2.0, freq * 3.01], [0.28, 0.16, 0.08], [0.55, 0.28, 0.12], attack=0.004)
        place_event(out, bell, onset, gain)
    return finalize(cathedral_reverb(out, 0.42, 0.24))


FLOW_RECIPES = {
    "door-open.ogg": door_open,
    "run-victory.ogg": run_victory,
    "run-defeat.ogg": run_defeat,
    "player-downed.ogg": player_downed,
    "revive-channel.ogg": revive_channel,
    "player-revived.ogg": player_revived,
    "ui-upgrade-pick.ogg": ui_upgrade_pick,
    "ui-click.ogg": ui_click,
    "ui-offer-open.ogg": ui_offer_open,
    "ui-replace-mode.ogg": ui_replace_mode,
    "ui-invite.ogg": ui_invite,
}
