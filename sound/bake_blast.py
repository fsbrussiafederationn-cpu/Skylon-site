"""Rebuild the three edited one-shots from the supplied source MP3.
Usage: python3 sound/bake_blast.py <source.mp3> (requires FFmpeg and SciPy).
The original MP3 is kept outside the project. See SOURCES.txt.
"""
from pathlib import Path
import base64
import hashlib
import subprocess
import sys
import numpy as np
from scipy import signal

SOURCE_SHA256 = "57ac0a6dca544d97daae074e3e0f59d0d84fc6bb9cb1d0570c6521c1e66b0b90"
RATE = 22050
CUTS = [
    ("blast",   2.158, 2.961, .305),
    ("blast_b", 4.141, 5.321, .502),
    ("blast_c", 8.437, 9.394, .432),
]

def render(source):
    if hashlib.sha256(source.read_bytes()).hexdigest() != SOURCE_SHA256:
        raise ValueError("Editing marks only apply to the supplied recording.")
    data = subprocess.check_output(["ffmpeg","-v","error","-i",str(source),"-ar","44100","-ac","2","-f","f32le","-"])
    mix = np.frombuffer(data,"<f4").reshape(-1,2).mean(axis=1, dtype=np.float64)
    mono = signal.resample_poly(mix, 1, 2)
    def highpass(cut, x):
        return signal.sosfiltfilt(signal.butter(2,cut,"highpass",fs=RATE,output="sos"),x)
    # Trim subsonic rumble, lift the transient for phone speakers.
    mono = highpass(36, mono)
    mono += .38*highpass(390, mono)
    for name,start,end,fade in CUTS:
        x = mono[round(start*RATE):round(end*RATE)].copy()
        t = np.arange(len(x))/RATE
        # Both endpoints are at zero. Highlights start 5–13 ms into the edit.
        x *= np.sin(np.minimum(1,t/.004)*np.pi/2)**2
        x *= np.sin(np.minimum(1,t[::-1]/fade)*np.pi/2)**2
        # Match the punch of the initial 120 ms and leave peak headroom.
        x = .80*np.tanh(x*.445/np.sqrt(np.mean(x[t < .12]**2)))
        assert x[0]==0 and x[-1]==0
        raw = np.rint(x*32767).astype('<i2').tobytes()
        print(name,len(x)/RATE,"seconds",len(raw),"bytes", "peak",abs(x).max(),"RMS", np.sqrt(np.mean(x*x)))
        text = '[gd_resource type="AudioStreamWAV" format=4]\n\n[resource]\n'
        text += f'resource_name = "{name}"\nformat = 1\nmix_rate = {RATE}\n'
        text += f'data = PackedByteArray("{base64.b64encode(raw).decode()}")\n'
        (Path(__file__).parent / "field" / (name+".tres")).write_text(text)

if __name__=="__main__":
    render(Path(sys.argv[1]))
