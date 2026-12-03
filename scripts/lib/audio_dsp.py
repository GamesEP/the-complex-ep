"""
Reusable DSP synthesis primitives for generating Gothic hack-and-slash SFX in `assets/`.

Every function operates on float64 mono arrays at 44,100 Hz so filters, resonances,
and pitch sweeps stay numerically clean before peak normalization and Ogg Vorbis encoding.
"""

from __future__ import annotations

import hashlib
import math
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 44100


def rng_for(name: str) -> np.random.Generator:
    """Deterministic per-cue RNG so regeneration is byte-stable."""
    digest = hashlib.sha256(name.encode("utf-8")).digest()
    seed = int.from_bytes(digest[:8], "little")
    return np.random.default_rng(seed)


def time_grid(duration: float, sr: int = SR) -> np.ndarray:
    n = max(int(round(duration * sr)), 1)
    return np.arange(n, dtype=np.float64) / sr


def env_ad(t: np.ndarray, attack: float, decay_pow: float = 2.0) -> np.ndarray:
    """Crisp attack-decay envelope spanning the full buffer."""
    dur = max(t[-1], 1e-6)
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    d = np.clip(1.0 - np.maximum(t - attack, 0.0) / max(dur - attack, 1e-4), 0.0, 1.0) ** decay_pow
    return a * d


def env_exp(t: np.ndarray, attack: float, tau: float) -> np.ndarray:
    """Fast attack with exponential tail."""
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / max(tau, 1e-4))


def lowpass(x: np.ndarray, cutoff: float, order: int = 4, sr: int = SR) -> np.ndarray:
    c = float(np.clip(cutoff, 20.0, sr * 0.45))
    sos = butter(order, c / (sr * 0.5), btype="low", output="sos")
    return sosfilt(sos, x)


def highpass(x: np.ndarray, cutoff: float, order: int = 4, sr: int = SR) -> np.ndarray:
    c = float(np.clip(cutoff, 20.0, sr * 0.45))
    sos = butter(order, c / (sr * 0.5), btype="high", output="sos")
    return sosfilt(sos, x)


def bandpass(x: np.ndarray, low: float, high: float, order: int = 3, sr: int = SR) -> np.ndarray:
    lo = float(np.clip(low, 20.0, sr * 0.42))
    hi = float(np.clip(high, lo + 25.0, sr * 0.46))
    sos = butter(order, [lo / (sr * 0.5), hi / (sr * 0.5)], btype="band", output="sos")
    return sosfilt(sos, x)


def sine_sweep(t: np.ndarray, f_start: float, f_end: float, curve: float = 1.0) -> np.ndarray:
    """Phase-continuous exponential/power frequency sweep."""
    u = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0) ** curve
    freqs = f_start * ((f_end / max(f_start, 1e-3)) ** u)
    phase = 2.0 * math.pi * np.cumsum(freqs) / SR
    return np.sin(phase)


def saw_sweep(t: np.ndarray, f_start: float, f_end: float, harmonics: int = 8) -> np.ndarray:
    """Band-limited additive sawtooth sweep for brass, horns, beams, and engines."""
    u = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0)
    freqs = f_start * ((f_end / max(f_start, 1e-3)) ** u)
    phase = 2.0 * math.pi * np.cumsum(freqs) / SR
    out = np.zeros_like(t)
    for k in range(1, harmonics + 1):
        out += ((-1.0) ** (k + 1)) * np.sin(k * phase) / k
    return out * 0.6


def sub_impact(t: np.ndarray, f_start: float = 145.0, f_end: float = 34.0, tau: float = 0.16) -> np.ndarray:
    """Punchy sub-bass drop with tight transient."""
    sig = sine_sweep(t, f_start, f_end, curve=0.55)
    return sig * env_exp(t, 0.003, tau)


def modal_ring(
    t: np.ndarray,
    freqs: list[float],
    taus: list[float],
    amps: list[float],
    attack: float = 0.002,
    pitch_bend: float = 1.0,
) -> np.ndarray:
    """Sum of decaying resonant partials (bronze plates, bells, glass, steel blades)."""
    out = np.zeros_like(t)
    u = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0)
    for f, tau, amp in zip(freqs, taus, amps):
        if pitch_bend != 1.0:
            f_curve = f * (1.0 + (pitch_bend - 1.0) * (1.0 - np.exp(-t / 0.04)))
            ph = 2.0 * math.pi * np.cumsum(f_curve) / SR
            partial = np.sin(ph)
        else:
            partial = np.sin(2.0 * math.pi * f * t)
        out += amp * partial * env_exp(t, attack, tau) * (1.0 - 0.05 * u)
    return out


def swept_noise(
    t: np.ndarray,
    rng: np.random.Generator,
    f_start: float,
    f_end: float,
    bandwidth: float = 0.45,
    chunks: int = 16,
) -> np.ndarray:
    """Crossfaded multi-band time-varying noise sweep (whooshes, slashes, wind dives)."""
    n = len(t)
    raw = rng.standard_normal(n)
    out = np.zeros(n, dtype=np.float64)
    hop = max(n // chunks, 64)
    for i in range(chunks + 1):
        center = i * hop
        if center >= n:
            break
        u = center / max(n - 1, 1)
        fc = f_start * ((f_end / max(f_start, 20.0)) ** u)
        lo = max(fc * (1.0 - bandwidth), 45.0)
        hi = min(fc * (1.0 + bandwidth), SR * 0.44)
        band = bandpass(raw, lo, hi, order=2)
        win = np.exp(-0.5 * ((np.arange(n) - center) / max(hop * 0.85, 1.0)) ** 2)
        out += band * win
    return out


def formant_voice(
    t: np.ndarray,
    rng: np.random.Generator,
    f0_start: float,
    f0_end: float,
    formants: list[tuple[float, float, float]],
    breath: float = 0.35,
) -> np.ndarray:
    """Guttural formant-filtered brass/roar source (war cries, boss roars, chants)."""
    u = np.clip(t / max(t[-1], 1e-6), 0.0, 1.0)
    vib = 1.0 + 0.025 * np.sin(2.0 * math.pi * 6.5 * t)
    f0 = (f0_start * ((f0_end / max(f0_start, 20.0)) ** u)) * vib
    phase = 2.0 * math.pi * np.cumsum(f0) / SR
    glottal = np.zeros_like(t)
    for k in range(1, 12):
        glottal += np.sin(k * phase) / (k**0.85)
    src = np.tanh(glottal * 1.4) + breath * rng.standard_normal(len(t))
    out = np.zeros_like(t)
    for center, width, gain in formants:
        out += gain * bandpass(src, center - width * 0.5, center + width * 0.5, order=2)
    return out


def place_event(buf: np.ndarray, event: np.ndarray, start_s: float, gain: float = 1.0) -> None:
    """Mix a shorter event into `buf` at `start_s` seconds."""
    idx = int(round(start_s * SR))
    if idx < 0 or idx >= len(buf):
        return
    end = min(idx + len(event), len(buf))
    buf[idx:end] += gain * event[: end - idx]


def glass_shards(
    duration: float,
    rng: np.random.Generator,
    count: int = 24,
    spread: float = 0.28,
    base_freq: float = 2400.0,
) -> np.ndarray:
    """Cascading crystalline stained-glass pings and micro-cracks."""
    t = time_grid(duration)
    out = np.zeros_like(t)
    for i in range(count):
        onset = float(rng.uniform(0.0, spread) ** 1.35)
        f1 = base_freq * float(rng.uniform(0.75, 2.4))
        f2 = f1 * float(rng.uniform(1.38, 1.92))
        f3 = f1 * float(rng.uniform(2.25, 3.15))
        seg_dur = min(0.24, max(duration - onset, 0.03))
        ts = time_grid(seg_dur)
        ping = modal_ring(
            ts,
            [f1, f2, f3],
            [float(rng.uniform(0.04, 0.12)), float(rng.uniform(0.025, 0.07)), 0.02],
            [0.65, 0.45, 0.25],
            attack=0.0008,
        )
        crack = highpass(rng.standard_normal(len(ts)), 4200.0) * env_exp(ts, 0.0005, 0.008) * 0.35
        amp = float(rng.uniform(0.35, 1.0)) * (1.0 - 0.35 * (i / max(count, 1)))
        place_event(out, ping + crack, onset, amp)
    return out


def chain_clinks(
    duration: float,
    rng: np.random.Generator,
    count: int = 16,
    start_s: float = 0.0,
    span_s: float = 0.42,
    bright: float = 1.0,
) -> np.ndarray:
    """Inharmonic heavy iron chain link clinks."""
    t = time_grid(duration)
    out = np.zeros_like(t)
    for i in range(count):
        onset = start_s + (i / max(count, 1)) * span_s + float(rng.uniform(-0.012, 0.012))
        onset = max(0.0, min(onset, duration - 0.02))
        ts = time_grid(min(0.11, duration - onset))
        f0 = float(rng.uniform(980.0, 1850.0)) * bright
        clink = modal_ring(
            ts,
            [f0, f0 * 1.47, f0 * 2.13, f0 * 3.09],
            [0.035, 0.024, 0.018, 0.012],
            [0.55, 0.45, 0.38, 0.25],
            attack=0.0007,
        )
        grit = bandpass(rng.standard_normal(len(ts)), 1800.0, 6200.0) * env_exp(ts, 0.0005, 0.012) * 0.45
        place_event(out, clink + grit, onset, float(rng.uniform(0.45, 1.0)))
    return out


def cathedral_reverb(x: np.ndarray, decay: float = 0.42, wet: float = 0.24, sr: int = SR) -> np.ndarray:
    """Compact prime-tap Schroeder-style gothic stone chamber reverb."""
    delays_ms = [19.3, 29.7, 41.1, 53.9, 67.3, 83.1]
    n = len(x)
    acc = np.zeros(n, dtype=np.float64)
    for d_ms in delays_ms:
        d = max(int(round(d_ms * sr / 1000.0)), 1)
        g = decay * (0.92 ** (d_ms / 25.0))
        y = np.zeros(n, dtype=np.float64)
        # 3-tap reflection series keeps reverb fast in pure NumPy without per-sample loops.
        for tap in range(1, 5):
            shift = d * tap
            if shift < n:
                y[shift:] += (g**tap) * x[: n - shift]
        acc += y / len(delays_ms)
    acc = lowpass(acc, 5200.0, order=2, sr=sr)
    return (1.0 - wet) * x + wet * acc


def soft_clip(x: np.ndarray, drive: float = 1.4) -> np.ndarray:
    return np.tanh(x * drive) / math.tanh(drive)


def finalize(x: np.ndarray, target_peak_db: float = -1.2, fade_out_s: float = 0.018) -> np.ndarray:
    """Remove DC offset, apply de-click fades, and normalize cleanly without clipping."""
    sig = np.asarray(x, dtype=np.float64).copy()
    sig -= float(np.mean(sig))
    fi = min(int(round(0.003 * SR)), len(sig) // 4)
    if fi > 1:
        sig[:fi] *= np.linspace(0.0, 1.0, fi)
    fo = min(int(round(fade_out_s * SR)), len(sig) // 3)
    if fo > 1:
        sig[-fo:] *= np.linspace(1.0, 0.0, fo) ** 1.5
    peak = float(np.max(np.abs(sig)))
    if peak > 1e-9:
        target_lin = 10.0 ** (target_peak_db / 20.0)
        sig *= target_lin / peak
    return np.clip(sig, -0.99, 0.99)


def write_ogg(path: Path, samples: np.ndarray, sr: int = SR, quality: int = 5) -> int:
    """Encode mono float64 samples in [-1, 1] to 44.1 kHz mono Ogg Vorbis via ffmpeg."""
    pcm = np.round(np.clip(samples, -1.0, 1.0) * 32767.0).astype(np.int16)
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        wav_path = Path(tmp.name)
    try:
        wavfile.write(wav_path, sr, pcm)
        proc = subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-v",
                "error",
                "-i",
                str(wav_path),
                "-ac",
                "1",
                "-ar",
                str(sr),
                "-c:a",
                "libvorbis",
                "-q:a",
                str(quality),
                str(path),
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"ffmpeg failed for {path.name}: {proc.stderr.strip()}")
    finally:
        wav_path.unlink(missing_ok=True)
    return path.stat().st_size
