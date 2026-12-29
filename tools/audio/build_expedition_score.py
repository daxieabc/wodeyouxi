"""Rebuild the score and the short mono one-shots. Run with NumPy and SciPy."""
import json
from pathlib import Path
import wave

import numpy as np
from scipy.signal import butter, sosfilt, resample_poly


ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "assets/sfx/expedition_v2"
SR = 24000
TAU = 2 * np.pi
RNG = np.random.default_rng(20261215)


def score():
    # Hand-aligned downbeats of battle_wind, including its tempo edits. Rebuild
    # this grid when replacing the source song. Do not extrapolate 126 BPM.
    anchors = {
        0: .388, 4: 8.016, 6: 11.822, 7: 13.695, 16: 30.837, 20: 38.435,
        32: 61.29, 38: 72.714, 39: 74.591, 48: 91.735, 54: 103.155,
        62: 118.382, 63: 120.197, 71: 135.43, 72: 137.232, 74: 141.041,
        75: 142.899, 78: 148.606, 80: 152.401, 85: 161.915, 86: 163.826,
        88: 167.538, 89: 169.357, 92: 175.023, 100: 190.258, 105: 199.778,
    }
    starts = np.interp(np.arange(106), list(anchors), list(anchors.values()))
    with wave.open(str(ROOT / "assets/music/battle_wind.wav")) as f:
        assert f.getframerate() == 48000 and f.getnframes() == 9763799
        samples = np.frombuffer(f.readframes(f.getnframes()), "<i2").reshape(-1, 2)
        audio = resample_poly(samples.mean(axis=1) / 32768, 1, 8)
    # Select two prominent, consonant pitch classes actually present in each
    # half-bar. Low and middle registers each have a vote. Reject semitone rubs.
    notes = np.arange(36, 85)
    centers = 440 * 2 ** ((notes - 69) / 12)
    hz = np.fft.rfftfreq(8192, 1/6000)
    bands = [np.where(np.abs(hz - f) < max(2.3, f * .025))[0] for f in centers]
    def harmony(at, end):
        strength = np.zeros(12)
        for offset in (.16, .48, .80):
            mid = round(6000 * (at + (end - at) * offset))
            part = audio[mid-1024:mid+1024]
            mag = np.abs(np.fft.rfft(part * np.hanning(len(part)), 8192))
            spectrum = np.array([mag[b].max() for b in bands])
            for window, weight in ((notes < 54, .85), (notes >= 54, 1.0)):
                power = spectrum[window] ** 1.5
                np.add.at(strength, notes[window] % 12, weight * power / max(1.e-8, power.sum()))
        primary = int(np.argmax(strength))
        possible = [(primary + i) % 12 for i in (3, 4, 5, 7, 8, 9)]
        second = max(possible, key=lambda n: strength[n])
        return [primary, second if strength[second] > .20 * strength[primary] else primary]

    bars = []
    for at, end in zip(starts, starts[1:]):
        mid = (at + end) / 2
        rms = np.sqrt(np.mean(audio[round(at*6000):round(end*6000)]**2))
        dynamic = round(float(np.clip(20 * np.log10(rms) + 17, -12, 1.5)), 1)
        bars.append([round(at*1000), dynamic, *harmony(at, mid), *harmony(mid, end)])
    # The coda is intentionally unaccompanied.
    bars.append([round(starts[-1]*1000)])
    (ROOT / "assets/music/expedition_score.json").write_text(
        "[\n" + ",\n".join("  " + json.dumps(row) for row in bars) + "\n]\n", encoding="ascii")


def time(length):
    return np.arange(round(SR*length)) / SR


def noise(t, low, high):
    sig = sosfilt(butter(3, (low, high), btype="bandpass", fs=SR, output="sos"),
                  RNG.standard_normal(len(t)))
    return sig / np.std(sig)


def tone(t, freq, ratios, attack, tail, bend=0):
    phase = TAU * freq * (t + bend * .036 * (1 - np.exp(-t/.036)))
    return (1 - np.exp(-t/attack)) * sum(
        vol * np.sin(phase * partial) * np.exp(-t * fall / tail)
        for partial, vol, fall in ratios)


def place(track, at, sound, gain=1):
    start = round(at*SR)
    n = min(len(track)-start, len(sound))
    if n > 0:
        track[start:start+n] += gain * sound[:n]


def write(name, sig, level=-18, room=.09):
    # Sparse early reflections, short fade and a hard peak ceiling. Normalize
    # the loudest 50 ms instead of amplifying one-shots with longer tails.
    sig = sig.copy()
    for delay, gain in ((.034, 1.), (.062, -.67), (.098, .36), (.153, .21)):
        place(sig, delay, sig.copy(), room*gain)
    sig -= sig.mean()
    sig[:72] *= np.sin(np.linspace(0,np.pi/2,72))**2
    sig[-720:] *= np.cos(np.linspace(0,np.pi/2,720))**2
    peak_rms = np.sqrt(np.max(np.mean(sig[:len(sig)//1200*1200].reshape(-1, 1200)**2, axis=1)))
    sig *= min(10**(level/20)/peak_rms, .42/np.abs(sig).max())
    with wave.open(str(DEST / (name + ".wav")), "wb") as f:
        f.setparams((1, 2, SR, 0, "NONE", ""))
        f.writeframes(np.rint(sig*32767).astype("<i2").tobytes())


WOOD = [(1, 1, 1), (2.005, .43, 1.7), (3.01, .25, 2.2), (5.02, .11, 3.9)]
GLASS = [(1, 1, 1), (2.01, .39, 1.3), (2.71, .1, 2.2), (4.04, .12, 2.5)]
SKIN = [(1, 1, 1), (1.58, .36, 1.55), (2.10, .28, 2.4), (3.04, .11, 3.3)]


def instruments():
    t = time(.76)
    air = noise(t, 1050, 3400)
    phase = TAU*392*(t - .001*np.exp(-t/.021)) + .21*np.sin(TAU*5.06*t)*np.minimum(t*5, 1)
    flute = np.sin(phase) + .19*np.sin(phase*2) + .08*np.sin(phase*3) + .022*air
    write("willow_flute", flute * (1-np.exp(-t/.045)) * np.exp(-t/.83) /
          (1 + np.exp((t-.49)/.036)), room=.14)
    t = time(.73)
    lute = tone(t, 293.665, WOOD, .004, .164, .012)
    lute += .37*tone(t, 292.4, WOOD, .009, .147, .006)
    write("dune_lute", lute + .065*noise(t, 930, 2900)*np.exp(-t/.018))
    t = time(1.64)
    bell = tone(t, 196, GLASS, .012, .367)
    bell += .32*tone(t, 196.9, GLASS, .014, .37)
    write("chapel_bell", bell, room=.18)
    t = time(.52)
    drum = tone(t, 81, SKIN, .002, .101, .39) + .14*noise(t, 145, 1300)*np.exp(-t/.031)
    write("frame_drum", drum, -16)


def signals():
    # A soft, front-loaded two-stroke warning. The existing low warning body
    # still plays underneath it. No shrill alarm frequencies are needed.
    t = time(.25)
    pulse = tone(t, 294, SKIN, .004, .037, .04)
    tap = pulse.copy()
    place(tap, .075, tone(t, 392, WOOD, .003, .036), 1.38)
    write("boss_accent", tap, -18, .027)
    t = time(.145)
    write("xp_mark", tone(t, 880, WOOD, .002, .019) +
          .17*noise(t, 800, 4100)*np.exp(-t/.024), -24, .035)
    # Four discrete signatures, close to the G minor / B-flat palette.
    for key, partials, notes in (
        ("warrior", SKIN, [(0, 196), (.083, 293.66)]),
        ("ranger", WOOD, [(0, 392), (.061, 587.33), (.118, 784)]),
        ("wizard", GLASS, [(0, 698.46), (.077, 466.16), (.151, 349.23)]),
        ("priest", GLASS, [(0, 392), (.099, 466.16)]),
    ):
        t = time(.41)
        phrase = np.zeros_like(t)
        for at, freq in notes:
            place(phrase, at, tone(t, freq, partials, .005, .065 if key != "priest" else .094))
        write("leader_" + key, phrase, -21, .15)


def details():
    t = time(1.33)
    birds = np.zeros_like(t)
    for at, length, hz, sweep, gain in ((.0,.148,2030,650,1), (.19,.112,2230,-411,.87),
                                        (.70,.162,1900,346,.6),(.91,.093,1950,-240,.48)):
        u = time(length)
        trill = np.sin(TAU*(hz*u + sweep*u**2/(2*length)) + .48*np.sin(TAU*22*u))
        place(birds, at, trill * np.sin(np.pi*u/length)**2, gain)
    write("forest_warbler", birds, -31, .28)
    t = time(1.8)
    gust = noise(t, 510, 2600)*(.67 + .19*np.sin(TAU*2.4*t) + .12*np.sin(TAU*4.4*t))
    write("desert_sand", gust * np.sin(np.pi*t/1.8)**2, -27)
    t = time(1.52)
    leaves = np.zeros_like(t)
    for start in RNG.uniform(.05,1.03,18):
        place(leaves, start, noise(t, 780, 3100)*np.exp(-t/.048)*(1-np.exp(-t/.023)),
              RNG.uniform(.3,1.0))
    write("graveyard_leaves", leaves, -29, .13)
    t = time(1.09)
    fire = np.zeros_like(t)
    for at in (.08, .27, .30, .76, .83):
        place(fire, at, noise(t, 350, 2900)*np.exp(-t/.022), RNG.uniform(.3,.9))
    write("camp_embers", fire + .07*noise(t, 180, 610)*np.sin(np.pi*t/1.09)**2, -29)
    t = time(.84)
    cup = tone(t, 1174.66, GLASS, .002, .077)
    place(cup, .25, tone(t, 880, GLASS, .002, .08), .73)
    place(cup, .26, tone(t, 164, WOOD, .002, .046), 1.1)
    write("tavern_cups", cup, -29, .21)


if __name__ == "__main__":
    DEST.mkdir(exist_ok=True, parents=True)
    score()
    instruments()
    signals()
    details()
