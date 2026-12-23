"""Cuts the real gunshots `make_weapon_sounds.py` lays under the code-made
guns, out of The Free Firearm Sound Library (Ben Jaszczak, CC0 1.0).

Only the short cuts are kept here (the library is 3.4 GB), and Godot never
sees them (`.gdignore`): what ships is the finished takes one folder up.
To cut them again, fetch the library's "Prepared SFX" folder (for example
from github.com/buddingmonkey/FreeFirearmsSFXLibrary) and run:

    python3 assets/sounds/weapons/recorded/cut_recordings.py "<...>/Prepared SFX"
"""

import os
import subprocess
import sys
import wave

import numpy as np

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
LENGTH = 0.32      # seconds kept: the shot and what is left of it in the open
LEAD = 0.0005      # kept before the shot, so its edge is whole

# Each voice: (recording, which shot in it, channel). All are the "near
# distance" recordings, which are dry: the place is added by the maker. One
# channel only: the two are from different spots, and mixed they cancel.
CUTS = {
    "shot_scrap": [("SKS/U_14P", 0, 0), ("SKS/U_14P", 1, 0), ("SKS/U_14P", 2, 1)],
    "shot_carbine": [("AR-15/D_32P", 0, 0), ("AR-15/D_32P", 1, 0), ("AR-15/D_32P", 0, 1)],
    "shot_smg": [("Carl Gustav M45/G_31P", 0, 0), ("Carl Gustav M45/G_31P", 1, 0), ("Carl Gustav M45/G_31P", 2, 0)],
    "shot_dmr": [("Mosin Nagant/M_21P", 0, 0), ("Mosin Nagant/M_21P", 1, 0), ("Mosin Nagant/M_21P", 2, 0)],
    "shot_shotgun": [("Nova/O_21P", 0, 0), ("Nova/O_21P", 1, 0), ("Model 12/K_22P", 0, 0)],
    "shot_pistol": [("Walther PPQ/X_39P", 0, 0), ("Walther PPQ/X_39P", 1, 0), ("Walther PPQ/X_39P", 2, 0)],
    "shot_mpistol": [("PPSh/P_30P", 0, 0), ("PPSh/P_30P", 1, 0), ("PPSh/P_30P", 2, 0)],
    "shot_cannon": [("Smith & Wesson 642/V_27P", 0, 0), ("Smith & Wesson 642/V_27P", 1, 0),
                    ("Smith & Wesson 642/V_27P", 0, 1)],
}


def load(path, channel):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ar", str(SR), "-f", "f32le", "-"],
            capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, 2)[:, channel].astype(float)


def shots(x):
    """Where each shot in a recording starts (samples), a second apart at least."""
    loud = np.abs(x) > 0.3 * np.max(np.abs(x))
    out = []
    for i in np.flatnonzero(loud):
        if not out or i - out[-1] > SR:
            out.append(i)
    return out


def main():
    library = sys.argv[1]
    for voice, cuts in CUTS.items():
        for k, (name, which, channel) in enumerate(cuts):
            x = load(os.path.join(library, name + ".wav"), channel)
            at = max(0, shots(x)[which] - int(LEAD * SR))
            cut = x[at:at + int(LENGTH * SR)].copy()
            fade = int(0.05 * SR)
            cut[-fade:] *= np.linspace(1, 0, fade)
            cut *= 0.95 / np.max(np.abs(cut))
            path = os.path.join(HERE, "%s_%d.wav" % (voice, k + 1))
            with wave.open(path, "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(SR)
                w.writeframes((cut * 32767).astype("<i2").tobytes())
            print(os.path.basename(path), name, "%.2f s in" % (at / SR))


if __name__ == "__main__":
    main()
