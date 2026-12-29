#!/usr/bin/env python3
"""Makes stick/GONGS/SETS from extracted G-series sounds (needs: pip install numpy scipy).

  python source/make_sets.py <RAM_WAV_Samples folder>

Each CIC file is one sample of group FF000000 (g01): 22050 Hz mono 16 bit, as loud as the CIC's stock file
(loudest 400 ms, K-weighted) where that is possible with a peak of at most -1 dBFS.
"""
import glob
import os
import sys
import wave

import numpy as np
from scipy.signal import lfilter, resample_poly

GONGS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "stick", "GONGS")
IDS = {
    "13_CCG_22050_Lo.wav": "09",        # CCG
    "02_RevG_22050_3x_Lo.wav": "14",    # Reverse
    "11_DG_22050_Lo.wav": "03",         # DG
    "04_IMG_22050_3x_Lo.wav": "10",     # IMG
}
STYLES = {"BMW": "BMWWave", "BMWI": "BMWiWave", "MINI": "MiniWave", "RR": "RollsRoyceWave"}


def read(path, rate):
    with wave.open(path, "rb") as w:
        if (w.getnchannels(), w.getsampwidth(), w.getframerate()) != (1, 2, rate):
            sys.exit("%s is not %d Hz mono 16 bit" % (path, rate))
        return np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768.0


def loudness(x):
    """Loudest 400 ms of a 22050 Hz sound, in LUFS."""
    x = resample_poly(x, 320, 147)
    x = lfilter([1.53512485958697, -2.69169618940638, 1.19839281085285], [1, -1.69065929318241, 0.73248077421585], x)
    x = lfilter([1, -2, 1], [1, -1.99004745483398, 0.99007225036621], x)
    c = np.cumsum(np.pad(x, 19200) ** 2)
    return -0.691 + 10 * np.log10((c[19200:] - c[:-19200]).max() / 19200)


def main(samples):
    for style, folder in STYLES.items():
        os.makedirs(os.path.join(GONGS, "SETS", style), exist_ok=True)
        for name, sid in IDS.items():
            found = glob.glob(os.path.join(glob.escape(samples), folder, "g01_*_id%s*.wav" % sid))
            if len(found) != 1:
                sys.exit("%s: %d files with id%s, expected 1" % (folder, len(found), sid))
            y = resample_poly(read(found[0], 48000), 147, 320)
            target = loudness(read(os.path.join(GONGS, "ORIGINALS_E90", name), 22050))
            gain = min(10 ** ((target - loudness(y)) / 20), 10 ** (-1 / 20) / abs(y).max())
            out = np.round(y * gain * 32767).astype("<i2")
            with wave.open(os.path.join(GONGS, "SETS", style, name), "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(22050)
                w.writeframes(out.tobytes())
            print("%-5s %-24s id%s  %+.1f dB to the stock sound" % (style, name, sid, loudness(out / 32768.0) - target))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
