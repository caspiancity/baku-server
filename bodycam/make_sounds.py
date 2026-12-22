#!/usr/bin/env python3
"""Build layered, full-bandwidth procedural SFX (48 kHz PCM, not 8-bit tones).
The sounds are original syntheses, not recordings or sampled copyrighted audio.
"""
from __future__ import annotations
import wave
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt

RATE = 48_000
RNG = np.random.default_rng(1031)
OUT = Path(__file__).resolve().parent / "sounds"
OUT.mkdir(parents=True, exist_ok=True)


def time_axis(seconds: float) -> np.ndarray:
    return np.arange(max(1, int(RATE * seconds)), dtype=np.float32) / RATE


def noise(seconds: float, low: float, high: float, decay: float = 0.0) -> np.ndarray:
    n = int(RATE * seconds)
    x = RNG.standard_normal(n).astype(np.float32)
    low = max(20.0, low)
    high = min(RATE * .48, high)
    if high <= low:
        high = min(RATE * .48, low + 100.0)
    sos = butter(4, [low, high], btype="bandpass", fs=RATE, output="sos")
    x = sosfilt(sos, x).astype(np.float32)
    peak = float(np.max(np.abs(x))) or 1.0
    x /= peak
    if decay:
        x *= np.exp(-time_axis(seconds) * decay)
    return x


def tone(seconds: float, frequency: float | np.ndarray, phase: float = 0.0) -> np.ndarray:
    t = time_axis(seconds)
    if np.isscalar(frequency):
        return np.sin(2.0 * np.pi * float(frequency) * t + phase).astype(np.float32)
    phase_curve = 2.0 * np.pi * np.cumsum(frequency.astype(np.float32)) / RATE
    return np.sin(phase_curve + phase).astype(np.float32)


def mix(seconds: float, *parts: tuple[float, np.ndarray, float]) -> np.ndarray:
    out = np.zeros(int(RATE * seconds), dtype=np.float32)
    for start, sample, gain in parts:
        at = int(start * RATE)
        if at >= len(out):
            continue
        count = min(len(sample), len(out) - at)
        if count > 0:
            out[at:at + count] += sample[:count] * gain
    return out


def room_echo(x: np.ndarray, wet: float = .23, outdoor: bool = False) -> np.ndarray:
    out = x.copy()
    reflections = [(.047, .24), (.091, .16), (.173, .095), (.287, .052)] if outdoor else [(.028, .22), (.056, .16), (.104, .10), (.169, .055)]
    for delay, gain in reflections:
        shift = int(delay * RATE)
        if shift < len(x):
            out[shift:] += x[:-shift] * gain * wet
    # Quiet, damped late tail, deliberately subtle to retain transient detail.
    tail = noise(len(x) / RATE, 120, 1900, 9.0)
    out += tail * (np.abs(x).max() or 1.0) * wet * .012
    return out


def write(name: str, x: np.ndarray, peak: float = .88) -> None:
    x = np.nan_to_num(x.astype(np.float32))
    m = float(np.max(np.abs(x))) or 1.0
    x = np.clip(x / m * peak, -1.0, 1.0)
    pcm = (x * 32767.0).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def gunshot(crack: float, body_hz: float, tail_seconds: float) -> np.ndarray:
    total = 1.45
    crack_env = np.exp(-time_axis(.12) * 42.0)
    crack_noise = noise(.12, 1700, 15_000) * crack_env
    pressure_t = time_axis(.42)
    pressure_env = np.exp(-pressure_t * 10.5)
    pressure = (np.sin(2 * np.pi * body_hz * pressure_t) +
                .28 * np.sin(2 * np.pi * body_hz * 1.72 * pressure_t + .7)) * pressure_env
    low_boom = noise(.42, 42, 430, 8.0) * .95
    mechanical = noise(.18, 650, 4200, 22.0)
    transient = mix(total,
                    (0.000, crack_noise, crack),
                    (0.002, pressure.astype(np.float32), 1.35),
                    (0.003, low_boom, 1.2),
                    (0.024, mechanical, .34),
                    (.055, noise(tail_seconds, 70, 1500, 4.5), .38))
    return room_echo(np.tanh(transient * 1.8), wet=.34, outdoor=True)


# Pistols have a sharper, shorter transient; the rifle has a deeper pressure wave.
write("pistol", gunshot(1.8, 74.0, .92))
write("rifle", gunshot(1.45, 52.0, 1.15))

# Reload: polymer magazine release, magazine seating, slide rack and final click.
reload_parts = [
    (.10, noise(.075, 900, 6200, 24), .50),
    (.34, noise(.18, 220, 2400, 9), .56),
    (.82, noise(.095, 1200, 8000, 28), .68),
    (1.12, noise(.20, 450, 5200, 15), .78),
    (1.41, noise(.07, 1500, 9000, 30), .54),
]
write("reload", room_echo(mix(1.65, *reload_parts), wet=.12), .74)

# Wooden door knock: a low resonant strike with a short hollow box resonance.
knock = noise(.22, 55, 900, 26) + .45 * tone(.22, 92) * np.exp(-time_axis(.22) * 18)
write("knock", room_echo(mix(1.20, (0.00, knock, 1.0), (.26, knock, .82), (.53, knock, 1.05)), wet=.31), .72)

# Two-tone emergency siren with a little harmonic content and a slow sweep.
t = time_axis(4.0)
cycle = (t % 1.6) / 1.6
freq = np.where(cycle < .5, 640.0 + cycle * 2.0 * 520.0,
                1160.0 - (cycle - .5) * 2.0 * 520.0).astype(np.float32)
phase = 2 * np.pi * np.cumsum(freq) / RATE
siren = np.sin(phase) + .19 * np.sin(phase * 2.0) + .07 * np.sin(phase * 3.0)
siren *= .72 + .28 * np.sin(2 * np.pi * t / 4.0) ** 2
write("siren", siren.astype(np.float32), .50)

# Radio: squelch, narrow-band static and a short synthetic carrier chirp.
static = noise(.48, 700, 4200, 2.2)
carrier = tone(.075, 1480) * np.exp(-time_axis(.075) * 16)
write("radio", mix(.62, (0.00, static, .72), (.13, carrier, .32), (.29, noise(.22, 950, 3600, 6), .44)), .42)

# Bootstep: low sole impact + gritty concrete scatter + small heel tap.
step = mix(.30,
           (0.00, noise(.12, 45, 260, 28), .90),
           (.018, noise(.10, 350, 2600, 34), .40),
           (.072, noise(.08, 850, 5200, 44), .13))
write("step", step, .30)

# Street ambience: soft wind, distant traffic rumble and irregular insect-like chirps.
amb_len = 10.0
t = time_axis(amb_len)
wind = noise(amb_len, 38, 480, 0.0) * (.55 + .22 * np.sin(2 * np.pi * t / 7.0))
traffic = noise(amb_len, 45, 150, 0.0) * .14
hum = .035 * np.sin(2 * np.pi * 60 * t) + .018 * np.sin(2 * np.pi * 120 * t)
chirps = np.zeros_like(t)
for start in [1.15, 3.7, 6.4, 8.7]:
    duration = .26
    idx = (t >= start) & (t < start + duration)
    local = t[idx] - start
    chirps[idx] += .035 * np.sin(2 * np.pi * (3400 + 550 * np.sin(local * 12)) * local) * np.sin(np.pi * local / duration) ** 2
write("ambient", wind + traffic + hum + chirps, .12)

print("Wrote layered 48 kHz PCM sound effects to", OUT)
