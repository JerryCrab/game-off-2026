"""Generate COLORFORT's original short sound effects as mono PCM WAV files."""

from array import array
from math import exp, sin, tau
from pathlib import Path
from random import Random
from sys import byteorder
from wave import open as wave_open

RATE = 44_100
OUTPUT = Path(__file__).resolve().parents[1] / "godot/resources/audio/sfx"


def tone(length, start_hz, end_hz, *, attack=0.004, decay=0.12, harmonics=0.0):
    """A continuously swept oscillator with an amplitude envelope."""
    phase = 0.0
    samples = []
    for index in range(round(length * RATE)):
        time = index / RATE
        pitch = start_hz * (end_hz / start_hz) ** (time / length)
        phase += tau * pitch / RATE
        wave = sin(phase) + harmonics * (0.5 * sin(2 * phase) + 0.25 * sin(3 * phase))
        samples.append(wave * min(1, time / attack) * exp(-time / decay))
    return samples


def noise(length, seed, *, attack=0.003, decay=0.09, filter_rate=0.25, bright=0.0):
    """Seeded noise with a low-pass layer and an optional brighter component."""
    rng = Random(seed)
    filtered = 0.0
    samples = []
    for index in range(round(length * RATE)):
        time = index / RATE
        raw = rng.uniform(-1, 1)
        filtered += filter_rate * (raw - filtered)
        samples.append((filtered + raw * bright) * min(1, time / attack) * exp(-time / decay))
    return samples


def write_clip(name, layers):
    length = max(round(offset * RATE) + len(samples) for offset, _, samples in layers)
    mix = [0.0] * length
    for offset, gain, samples in layers:
        start = round(offset * RATE)
        for index, value in enumerate(samples, start):
            mix[index] += value * gain
    fade = min(round(0.016 * RATE), length)
    for index in range(fade):
        mix[length - 1 - index] *= index / fade
    peak = max(abs(value) for value in mix)
    pcm = array("h", (round(value / peak * 22_000) for value in mix))
    if byteorder != "little":
        pcm.byteswap()
    with wave_open(str(OUTPUT / f"{name}.wav"), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(pcm.tobytes())


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    clips = {
        "knife_swing": [
            (0, 1, noise(0.095, 10, attack=0.026, decay=0.04, filter_rate=0.48, bright=0.43)),
            (0.025, 0.20, tone(0.06, 1550, 620, decay=0.027)),
        ],
        "sword_swing": [
            (0, 1, noise(0.21, 21, attack=0.048, decay=0.075, filter_rate=0.16, bright=0.12)),
            (0.021, 0.33, tone(0.15, 390, 105, attack=0.028, decay=0.06, harmonics=0.5)),
        ],
        "pistol_fire": [
            (0, 0.85, noise(0.11, 32, bright=0.38, decay=0.024)),
            (0, 0.75, tone(0.12, 310, 84, decay=0.042, harmonics=0.45)),
        ],
        "automatic_fire": [
            (0, 0.93, noise(0.073, 42, decay=0.016, filter_rate=0.55, bright=0.44)),
            (0, 0.55, tone(0.07, 460, 126, decay=0.023, harmonics=0.65)),
            (0.019, 0.24, noise(0.056, 43, decay=0.019, bright=0.72)),
        ],
        "shotgun_fire": [
            (0, 1.24, noise(0.22, 54, decay=0.056, filter_rate=0.18, bright=0.34)),
            (0, 0.95, tone(0.21, 190, 46, decay=0.070, harmonics=0.25)),
            (0.026, 0.33, noise(0.18, 55, decay=0.068, filter_rate=0.28)),
        ],
        "rainbow_fire": [
            (0, 0.43, noise(0.078, 65, decay=0.020, bright=0.52)),
            (0, 0.82, tone(0.11, 1950, 410, decay=0.037, harmonics=0.46)),
            (0.016, 0.29, tone(0.095, 780, 1130, decay=0.052)),
        ],
        "sword_spin": [
            (0, 1, noise(0.34, 76, attack=0.074, decay=0.20, filter_rate=0.25)),
            (0.035, 0.49, tone(0.27, 230, 720, attack=0.060, decay=0.22, harmonics=0.4)),
        ],
        "enemy_fire": [
            (0, 0.78, tone(0.12, 670, 230, decay=0.052, harmonics=0.55)),
            (0, 0.37, noise(0.072, 82, decay=0.023, bright=0.31)),
        ],
        "enemy_hit": [
            (0, 0.92, noise(0.11, 94, decay=0.037, filter_rate=0.28, bright=0.22)),
            (0, 0.36, tone(0.08, 390, 181, decay=0.023)),
        ],
        "player_hurt": [
            (0, 0.86, tone(0.24, 185, 73, decay=0.10, harmonics=0.85)),
            (0, 0.70, noise(0.19, 107, decay=0.074, filter_rate=0.17, bright=0.24)),
            (0.057, 0.38, tone(0.16, 620, 186, attack=0.018, decay=0.068, harmonics=0.65)),
        ],
        "laser_warning": [
            (offset, 1, tone(0.09, hz, hz * 1.04, attack=0.01, decay=0.09, harmonics=0.2))
            for offset, hz in [(0, 640), (0.12, 830), (0.24, 1150)]
        ],
        "laser_fire": [
            (0, 0.89, tone(0.34, 1840, 198, decay=0.17, harmonics=0.9)),
            (0, 0.55, noise(0.29, 119, decay=0.12, bright=0.55)),
            (0.022, 0.64, tone(0.34, 480, 81, decay=0.15, harmonics=0.50)),
        ],
        "guard_break": [
            (0, 1, noise(0.28, 132, decay=0.115, filter_rate=0.54, bright=0.52)),
            (0, 0.53, tone(0.22, 1580, 290, decay=0.083, harmonics=0.70)),
            (0.051, 0.37, tone(0.22, 980, 196, decay=0.075, harmonics=0.46)),
        ],
        "color_shift": [
            (0, 0.9, tone(0.16, 490, 1030, attack=0.015, decay=0.078)),
            (0.074, 0.47, tone(0.10, 1360, 1490, decay=0.066)),
        ],
        "weapon_pickup": [
            (index * 0.058, 1, tone(0.16, hz, hz, attack=0.008, decay=0.108, harmonics=0.2))
            for index, hz in enumerate([520, 658, 932])
        ],
        "boss_defeat": [
            (0, 1, noise(0.61, 149, decay=0.24, filter_rate=0.095, bright=0.13)),
            (0, 0.71, tone(0.56, 125, 36, decay=0.26, harmonics=0.4)),
            (0.095, 0.32, tone(0.44, 503, 79, attack=0.02, decay=0.21)),
        ],
    }
    for name, layers in clips.items():
        write_clip(name, layers)


if __name__ == "__main__":
    main()
