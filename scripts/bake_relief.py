"""Rebuild the signed height samples. Run once from the project root, outside the game."""
from pathlib import Path
import os
import subprocess
import tempfile
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

# 8192 m, 4 m samples, spare margin outside the map.
N = 2049
rng = np.random.default_rng(998630)
z, x = np.mgrid[-1024:1025,-1024:1025].astype(np.float32)*4

def noise(length):
    edge = int(8192/length)+6
    m = rng.normal(0, 1, (edge, edge)).astype(np.float32)
    return map_coordinates(m, [(z+4096)/length+2,(x+4096)/length+2], order=3)

def bell(dist, radius):
    return np.exp(-np.square(dist/radius))

def ramp(dist, width):
    a = (dist/width).clip(0, 1)
    return a*a*(3-2*a)

def area(cx, cz, wx, wz):
    return np.hypot(np.maximum(abs(x-cx)-wx,0),np.maximum(abs(z-cz)-wz,0))

# A folded watershed with smaller tributaries and broken shoulders.
warp = noise(178)*13 + noise(47)*2.1
roll = 18*noise(410) + 10*noise(147) + 2.65*noise(54)
rise = 24 + roll + 2.4*noise(32)
upland = np.clip(rise, -7, 75)
branch = np.abs(80*noise(205) + warp)
ravine = 20*bell(branch,25) + 6*bell(branch,7)
# The floodplain remains lower than the surrounding ridge.
t = np.maximum(0,abs(z+30)-130)
road = np.sign(z+30)*(25*(1-np.cos(t*.008))+6*(np.cos(t*.02)-1))
dx = x-road
river = np.abs(dx+67+18*np.sin(.026*z)+6*np.sin(.054*z))-11.5-2*np.sin(.049*z)
dirt = abs(dx-65-9*(1-np.cos(t*.019)))
far = ramp(abs(dx)-68,280)
elev = upland*(.23+.77*far) - ravine*(.42+.58*far)
elev += .51*noise(13) + 1.4*noise(34)
# The campground opens into a wooded saddle with an eroded gully to the east.
hollow = x-167 - 23*np.sin(z*.019) - 7*np.sin(z*.048) - 1.7*noise(30)
rim = bell(z-492,231)
east = 19*bell(x-182,145)+17*bell(x-313,99)
hills = east - 26*bell(hollow,35) - 7*bell(hollow,10)
hills += 15*bell(x-93,51)*bell(z-574,59)
hills += 17*bell(x-54,55)*bell(z-504,60)
hills += 7*bell(x-18,40)*bell(z-649,62)
elev = elev*(1-.55*rim*bell(x-183,205)) + hills*rim
# A second stream winds across the meadows south of the village.
stream = z-268 - 24*np.sin(x*.021) - 6*np.cos(x*.067) - warp*.4
elev -= (16*bell(stream,31)+4*bell(stream,10))*bell(x-90,184)
elev += 19*bell(x-371,98)*bell(z+80,92)+15*bell(z+200,109)*bell(x-171,192)
# Blend out at roads, inhabited areas, the river and the starting strip.
margin = np.minimum.reduce([abs(dx)-11, dirt-8, river-6,
    area(158,-28,160,67),area(27,-115,24,19),area(67,630,21,17),
    area(67,609,8,56),area(16,-77,8,40)])
edge = ramp(margin,54+np.clip(warp*.44,-11,11))
elev *= edge
elev += (.26*noise(17)+.105*noise(7))*ramp(margin,13)
# Limit grade before sampling so tight bends never turn into cliffs.
elev[margin<=0] = 0
for unused in range(3):
    for axis in (0,1):
        for d in (-1,1):
            neighbor = np.roll(elev, d, axis=axis)
            elev = np.clip(elev, neighbor-2.27, neighbor+2.27)
    elev = gaussian_filter(elev, .64, mode="nearest")
    elev[margin<=0] = 0
# Break up smooth banks with pockets of shallow erosion, away from roads.
fold = (.86*noise(26) + .21*noise(11) + .06*noise(6))*ramp(margin,16)
elev += fold
elev = gaussian_filter(elev,.51,mode='nearest')
elev[margin<=0] = 0
# Store the same half-float samples for GodotPhysics, script and vertex shaders.
with tempfile.TemporaryDirectory() as temp:
    raw = Path(temp)/"heights.bin"
    (elev/4).astype("<f2").tofile(raw)
    subprocess.run([os.environ.get("GODOT_BIN","godot"),"--headless","--script",
                    "scripts/save_relief.gd","--",str(raw)],check=True)
print("Elevation",elev.min(),elev.max(),"metres")
