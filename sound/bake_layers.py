"""Re-bake the original mechanical and instrument layers. Requires Python+NumPy.
The APK only reads native AudioStreamWAV resources, no runtime synthesis.
"""
from pathlib import Path
from base64 import b64encode
import numpy as np

rng = np.random.default_rng(413)
RATE = 22050
TAU = np.pi * 2


def time(seconds=1):
    return np.arange(round(seconds * RATE)) / RATE


def tone(t, hz):
    return np.sin(TAU * t * hz)


def band(t, low, high):
    # Periodic noise avoids a discontinuity at the join of each loop.
    f = np.fft.rfftfreq(len(t), 1 / RATE)
    a = rng.normal(size=len(f)) + 1j * rng.normal(size=len(f))
    x = np.fft.irfft(a * np.exp(-((f - (high + low) / 2) / ((high - low) / 2)) ** 2 * 1.8), n=len(t))
    return (x - x.mean()) / x.std()


def decay(t, at, seconds, attack=0.005):
    s = np.maximum(0, t-at)
    return (1 - np.exp(-s/attack)) * np.exp(-s/seconds)


def save(name, y, loop=False):
    if not loop:
        y[:40] *= np.linspace(0, 1, 40)
        y[-200:] *= np.linspace(1, 0, 200)
    y = np.tanh(.98 * y / np.max(np.abs(y))) * 1.07
    raw = b64encode(np.rint(y * 32767).astype('<i2').tobytes()).decode()
    text = f'[gd_resource type="AudioStreamWAV" format=4]\n\n[resource]\n'
    text += f'resource_name = "{name}"\nformat = 1\nmix_rate = {RATE}\n'
    if loop:
        text += f'loop_mode = 1\nloop_end = {len(y)}\n'
    text += f'data = PackedByteArray("{raw}")\n'
    (Path(__file__).parent / (name + ".tres")).write_text(text)


t = time()
pump = tone(t, 118) + .47*tone(t, 236) + .23*tone(t, 472) + .34*band(t, 400, 1900)
save('pump', pump*(1+.1*tone(t, 13)) + .52*band(t, 180, 400), True)
screw = tone(t, 345) + .28*tone(t, 690) + .17*tone(t, 1380) + .66*band(t, 730, 1690)
save('screw', screw*(1+.31*tone(t, 21)) + .4*band(t, 280, 415), True)
t = time(2)
vortices = .6 + .17*tone(t, 7) + .17*tone(t, 8.5) + .08*tone(t, 24) + .11*band(t, 1, 6)
save('buffet', vortices*(band(t, 38, 190) + .36*band(t, 210, 860) + .12*band(t, 1210, 3190)), True)
save('rush', (1+.14*band(t, 2, 14))*(band(t, 120, 470) + .68*band(t, 500, 1980)), True)
save('friction', (.9+.19*tone(t, 13))*(band(t, 930, 2600) + .54*band(t, 430, 540) + .35*band(t, 170, 390)), True)

t = time(.34)
klak = band(t, 120, 710)+.42*band(t, 1600, 5200)
save('latch', klak*(decay(t, 0, .026, .0007) + .48*decay(t, .066, .04, .0008)) + 1.36*tone(t, 163)*decay(t,.004,.045))
t = time(.19)
save('seam', (tone(t, 93) + .54*band(t, 200, 820))*decay(t, .001, .026, .001))
t = time(.71)
wheel = np.sin(TAU * (798*t-390*t*t) + .1*band(t, 210, 1900))
body = 1.4*tone(t,88) + .52*band(t,95,760)
save('contact', body*decay(t,.01,.115) + (wheel + .51*band(t,520,2000))*decay(t,.027,.143,.024))
t = time(.61)
save('stall', (tone(t,511) + .3*tone(t,1022))*(decay(t,.01,.071)+decay(t,.195,.093)) + .13*band(t,190,1540)*decay(t,0,.088))
save('chime', (tone(t, 440)+.3*tone(t,880))*decay(t,0,.115)+.42*tone(t,660)*decay(t,.054,.084))
save('settle', tone(t,352)*decay(t,0,.081)+tone(t,528)*decay(t,.097,.083))
