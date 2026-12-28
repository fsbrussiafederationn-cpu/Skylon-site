"""Generate original game sounds with NumPy.
No network calls, no microphone, no player data. Run outside Godot.
"""
from pathlib import Path
import base64
import numpy as np

OUT = Path(__file__).parent / 'field'
OUT.mkdir(exist_ok=True)
R = 12000
rng = np.random.default_rng(551)
pi = np.pi
tau = 2*pi


def time(sec):
    return np.arange(round(sec*R))/R


def tone(hz, t):
    return np.sin(tau*hz*t)


def noise(lo, hi, t):
    f = np.fft.rfftfreq(len(t), 1/R)
    y = (rng.normal(size=len(f))+1j*rng.normal(size=len(f)))
    x = np.fft.irfft(y*np.exp(-2.*((2*f-lo-hi)/(hi-lo))**2), n=len(t))
    return (x-x.mean())/max(x.std(),1e-10)


def hit(t, when, sec=.17, rise=.004):
    a = np.maximum(0., t-when)
    return (1.-np.exp(-a/rise))*np.exp(-a/sec)


def save(label, x, loop=False, channel=None):
    x = x - x.mean()
    if not loop:
        x[:30] *= np.linspace(0,1,30)
        x[-120:] *= np.linspace(1,0,120)
    x = .85*np.tanh(x*min(.24/x.std(),1.42/np.max(np.abs(x))))
    if channel is not None:
        pcm = np.zeros((len(x),2))
        pcm[:,channel] = x
        x = pcm
    raw = base64.b64encode(np.rint(x*32767).astype('<i2').tobytes()).decode()
    text = '[gd_resource type="AudioStreamWAV" format=4]\n\n[resource]\n'
    text += f'resource_name = "{label}"\nformat = 1\nmix_rate = {R}\n'
    if channel is not None:
        text += "stereo = true\n"
    if loop:
        text += f'loop_mode = 1\nloop_end = {len(x)}\n'
    text += f'data = PackedByteArray("{raw}")\n'
    (OUT / (label + '.tres')).write_text(text)


# Camera-dependent engine harmonics. Integer loop periods and circular noise.
t = time(1.)
for i,(l,h) in enumerate(((84,517),(67,421),(41,176))):
    core = .8*tone(l,t)+.3*tone(2*l,t)+.23*tone(l*3,t)
    hiss = (.48*noise(45,170,t)+.15*noise(440,860,t))
    if i < 2:
        x = core + hiss + (.38*tone(h,t)+.22*tone(h+3,t))*(1+.11*noise(3,21,t))
    else:
        x = core*(.6+.5*tone(13,t)) + hiss*(1.+.7*tone(26,t)) + .21*tone(h,t)
    save('core'+str(i),x,True)
save('jet',(.65*noise(67,160,t)+.37*noise(250,1980,t)+.34*tone(181,t))*(1+.17*noise(3,8,t)),True)
save('cabin',.7*tone(115,t)+.24*tone(230,t)+.16*tone(465,t)+noise(230,780,t)+.2*noise(780,2310,t),True)
save('fuel',.54*noise(93,420,t)+(.63*tone(73,t)+.3*tone(292,t))*(1+.65*tone(6,t)),True)
save('spray',noise(940,3970,t)+.6*noise(200,850,t),True)
save('skid',(.56*noise(750,2300,t)+.52*tone(761,t)+.3*tone(864,t))*(1.+.19*noise(3,19,t)),True)
save('bracing',.3*noise(170,660,t)+(.42*tone(149,t)+.28*tone(223,t))*(.2+.65*noise(3,17,t)),True)
save('whistle',.4*noise(200,1000,t)+noise(620,764,t)*.35+noise(44,175,t), True)
t = time(2.)
save('gust',(.86*noise(40,217,t)+.42*noise(310,1440,t))*(1.+.23*noise(1,4,t)),True)
save('snow',noise(490,2150,t)*(.9+.15*noise(4,22,t))+.3*noise(250,410,t),True)
save('surf',noise(90,360,t)+noise(210,1900,t)*(.5+.32*tone(.5,t)),True)
save('town',.51*noise(80,360,t)+.16*noise(280,1420,t)+.23*tone(98,t)+.14*tone(110,t),True)
drops = noise(800,4730,t)*.12
for i in range(108):
    when = rng.uniform(.0,1.92)
    drops += hit(t,when,.013,.0007)*(tone(rng.uniform(350,2180),t)+noise(1310,4690,t)*.42)
save('drops',drops,True)
t=time(3.)
rolling = noise(28,111,t) + .33*noise(128,380,t)
save('thunder',rolling*(.63*hit(t,.013,.73)+hit(t,.19,.59,.071)+.44*hit(t,.87,.67,.19))+.3*noise(345,2400,t)*hit(t,.011,.11))
t=time(1.2)
save('vent',np.sin(tau*(655*t-219*t*t))*hit(t,.021,.35,.08)+1.4*noise(380,2250,t)*hit(t,.05,.22,.06))
save('rise',np.sin(tau*(221*t+174*t*t))*hit(t,.08,.51,.22)+noise(120,1860,t)*hit(t,.13,.32,.27))
save('dust',noise(89,518,t)*(.86+.5*noise(6,23,t)),True)
t=time(.48)
save('couple',(.63*tone(204,t)+.64*noise(640,4100,t))*(hit(t,.02,.055)+.62*hit(t,.13,.073)))
save('thump',noise(61,260,t)*hit(t,.015,.11)+.4*noise(270,1100,t)*hit(t,.058,.09))
# D minor. Short plucked motif played by an in-game step sequencer.
t=time(1.8)
x=(tone(293.66,t)+.48*tone(587.3,t)+.23*tone(884,t)+.1*tone(1474,t))*hit(t,.004,.52,.021)
save('keys',x+.19*np.roll(x,2670)+.084*np.roll(x,4301))
t=time(3.)
x=(tone(147,t)+.38*tone(220,t)+.28*tone(294,t)+.12*tone(589,t)+.16*tone(148,t))
save('pad',x*(.58+.22*tone(1./3.,t))+.083*noise(88,470,t),True)
t=time(1.)
save('drum',np.sin(tau*(51*t+.54*(1.-np.exp(-t*40.))))*hit(t,.0,.16,.004)+.38*noise(170,1160,t)*hit(t,.006,.064))

# Auxiliary effects recorded as compact native resources.
t=time(1.6)
save('metal_rain',noise(370,2580,t)*.21+sum(
    hit(t,rng.uniform(0.,1.54),.018,.001)*tone(rng.uniform(260,1460),t)
    for i in range(120)),True)
t=time(1.)
save('bearings',noise(90,340,t)*(.53+.33*tone(17,t))+.31*tone(102,t)+.23*tone(303,t),True)
save('propeller',noise(49,440,t)*(.84+.13*tone(14,t))+.48*tone(60,t)+.37*tone(119,t),True)
t=time(2.)
save('horn', (tone(165,t)+.71*tone(219,t)+.51*tone(332,t)+.29*tone(437,t)+.08*noise(81,800,t))*(hit(t,.012,.82,.055)+.39*hit(t,.5,.5,.08)))
save('rails',noise(92,380,t)*.48+.38*noise(720,1130,t)+sum(hit(t,.25*i+off,.031,.002)*(tone(197,t)+noise(230,1890,t)) for off in (.01,.08) for i in range(8)),True)
for i in range(3):
    t=time([1.13,.97,1.31][i])
    # Two power-assisted mechanisms and an older canopy sliding along narrow rails.
    r=t/t[-1]
    soft=noise(410,1700,t)
    if i==2:
        sound=soft*(.6+.5*noise(2,13,t))+.41*noise(100,1090,t)
    else:
        sound=(.71-.2*i)*soft+tone(279+61*i,t)*.54+.28*noise(95,470,t)
    e=hit(r,.012,.047,.0013)+.64*hit(r,.86,.06,.003)
    save('cover'+str(i),sound*np.sin(pi*r)**1.6+.92*e*(noise(180,820,t)+noise(500,3400,t)))
# User-supplied impacts are edited separately by bake_blast.py.
# Keep the original PRNG sequence for the release cue and keys.
for _ in range(10):
    rng.normal(size=round(1.87*R)//2+1)
t=time(.42)
save('release',hit(t,.006,.047,.001)*(.5*tone(343,t)+noise(385,3149,t))+
     hit(t,.028,.095,.006)*noise(83,326,t)+.35*hit(t,.08,.096,.018)*noise(370,1120,t))
for i,name in enumerate(('left','right')):
    t=time(.55)
    save('test_'+name,(tone(421,t)+.45*tone(632,t)+.4*noise(160,1290,t))*(hit(t,.009,.067,.012)+hit(t,.235,.085,.014)),channel=i)

# Keybed foley. A damped cap, a shorter metal spring, and a quiet bottom-out.
# Durations are short enough for fast menu navigation. No continuous tones.
R=22050
for label,hz,sec,bump,ratio in [
    ('click',592,.071,.009,.34),
    ('select',296,.119,.024,.72),
    ('back',322,.067,.012,.32),
    ('confirm',465,.113,.020,.59),
    ('on',675,.087,.014,.61),
    ('off',394,.081,.017,.57),
    ('start',250,.153,.032,.87)]:
    t=time(sec)
    cap=.84*noise(hz*.65,hz*2.7,t)+.31*tone(hz*1.03,t)+.17*tone(hz*1.71,t)
    spring=.57*noise(hz*1.7,hz*8.6,t)*hit(t,.0009,.0038,.00024)
    floor=1.1*noise(137,610,t)+.76*tone(hz*.64,t)
    save('key_'+label,cap*hit(t,.001,sec*.119,.00051)+spring+ratio*floor*hit(t,bump,sec*.153,.00087))
entries=sorted(p.stem for p in OUT.glob('*.tres'))
(OUT.parent/'field.gd').write_text('extends RefCounted\n## Native clips and channel tests, unpacked without a decoder.\nconst CLIPS := {\n'+
    ''.join(f'    "{name}":preload("res://sound/field/{name}.tres"),\n' for name in entries)+'}\n')
print('Audio resource bytes:',sum(p.stat().st_size for p in OUT.glob('*.tres')))
