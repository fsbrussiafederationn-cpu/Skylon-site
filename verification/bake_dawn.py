"""Bake one tiling cloud height, sun exposure and turbulence field.
Optional developer tool. The phone samples a small shared mipmapped texture.
Run from the root with numpy, scipy and Pillow installed.
"""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, gaussian_filter

N = 768
random = np.random.default_rng(10837)
y, x = np.indices((N, N), dtype=np.float32)


def noise(scale, u=x, v=y):
    field = random.standard_normal((scale, scale), dtype=np.float32)
    return map_coordinates(field, [v * (scale/N), u * (scale/N)],
                           order=3, mode="grid-wrap")


def soft_cells(count, u, v):
    field = random.uniform(.06, .94, (count, count, 3)).astype(np.float32)
    a, b = u * (count/N), v * (count/N)
    ix, iy = np.floor(a).astype(np.int32), np.floor(b).astype(np.int32)
    out = np.zeros_like(u)
    for dx in [-1, 0, 1]:
        for dy in [-1, 0, 1]:
            sites = field[(ix + dx) % count, (iy + dy) % count]
            r2 = (ix+dx+sites[:,:,0]-a)**2+(iy+dy+sites[:,:,1]-b)**2
            out += np.exp(-5.3*r2) * (sites[:,:,2]*.59+.42)
    return np.sqrt(out)


def bake():
    swirl = noise(9)*10 + noise(22)*4 + noise(47)*1.8 + noise(104)*.7
    warp = noise(8)*12 + noise(24)*4 + noise(50)*1.6 + noise(113)*.8
    u, v = x+swirl, y+warp
    large = noise(6,u,v)*.41 + noise(11,u,v)*.24
    puff = soft_cells(9,u,v)*.75 + soft_cells(21,u,v)*.43 + soft_cells(43,u,v)*.19
    fine = sum(noise(13*2**i, u,v) * .55**i for i in range(6))
    curl = sum((1.-np.abs(noise(26*2**i,u,v))) * .58**i for i in range(5))
    h = large + puff + np.clip(puff,.2,1.3)*(.16*fine+.085*curl)
    h = gaussian_filter(np.clip(.175 + .261*h,0,1),.78,mode="wrap")
    # Integrate penumbra towards a grazing key light from +X, -Z.
    occ = np.zeros_like(h)
    for i in range(2, 128, 2):
        over = np.roll(h,(round(.34*i),-i),axis=(0,1))-h-.00198*i
        occ += np.maximum(over,0) / (6+i)
    diffuse = np.roll(h,2,axis=1)-np.roll(h,-2,axis=1)
    lit = (.27+.68*np.exp(-4.3*occ) + .115*np.tanh(diffuse*13))
    detail = .39+.115*noise(4)+.097*fine+.122*curl
    rgb = np.stack((h,lit,detail),axis=2)
    result = np.rint(np.clip(rgb,0,1)*255.).astype("uint8")
    Image.fromarray(result).save(Path("lobby/dawn.webp"),quality=96,method=6)


if __name__ == "__main__":
    bake()
