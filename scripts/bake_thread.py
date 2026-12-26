import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates
rng=np.random.default_rng(8142)
n=512
y,x=np.mgrid[0:n,0:n]/n
def noise(n, x=x,y=y):
 a=map_coordinates(rng.normal(size=(n,n)),[x*n,y*n],order=3,mode='grid-wrap')
 return (a-a.mean())/a.std()
u=x+.011*noise(8)+.004*noise(31)
v=y+.011*noise(8)+.004*noise(31)
a=noise(5,u,v)+noise(11,u,v)*.62+noise(24,u,v)*.37+noise(65)*.18+noise(142)*.09+noise(300)*.05
b=noise(8,u,v)+noise(17,u,v)*.55+noise(31,u,v)*.22+noise(52)*.18+noise(144)*.14+noise(300)*.08
c=noise(32)*.19+noise(135)*.35+rng.normal(size=(n,n))
Image.fromarray(np.uint8(np.clip(np.dstack((a,b,c))*42+128,0,255))).save('assets/pad/thread.png')
