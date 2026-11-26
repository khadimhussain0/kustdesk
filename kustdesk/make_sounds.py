"""Synthesize short mouse sounds (press click, release click, wheel tick) as 16-bit mono WAVs."""
import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 44100


def render(duration_ms, parts, noise, peak, seed):
    rng = random.Random(seed)
    n = int(RATE * duration_ms / 1000)
    out = []
    for i in range(n):
        t = i / RATE
        s = 0.0
        for freq, tau_ms, amp in parts:
            s += amp * math.exp(-t / (tau_ms / 1000)) * math.sin(2 * math.pi * freq * t)
        n_amp, n_tau = noise
        s += n_amp * math.exp(-t / (n_tau / 1000)) * (rng.random() * 2 - 1)
        fade_in = min(1.0, i / (RATE * 0.00015))
        fade_out = min(1.0, (n - i) / (RATE * 0.002))
        out.append(s * fade_in * fade_out)
    m = max(abs(v) for v in out) or 1.0
    return [v / m * peak for v in out]


def write(path, samples):
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, v)) * 32767)) for v in samples))


def main(out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    # Microswitch press: sharp snap, plastic body ring, small low thump.
    write(out / "kust_click_down.wav",
          render(30, [(4200, 2.6, 0.55), (1900, 4.5, 0.38), (190, 6.0, 0.22)], (0.95, 1.1), 0.92, 1))
    # Release: lighter and a touch higher.
    write(out / "kust_click_up.wav",
          render(22, [(4900, 2.0, 0.45), (2400, 3.2, 0.28)], (0.8, 0.8), 0.6, 2))
    # Wheel notch: tiny dry tick.
    write(out / "kust_wheel_tick.wav",
          render(10, [(3100, 1.3, 0.4), (1500, 2.0, 0.2)], (0.7, 0.45), 0.42, 3))


if __name__ == "__main__":
    main(sys.argv[1])
