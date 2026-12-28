"""Reproducible, offline game terrain synthesis for the four additional regions.
Run from project root with Python, scipy, numpy and Pillow. No source artwork.
Each binary stores a relief card, a regular physics grid, surface albedo and bathymetry.
"""
from pathlib import Path
import numpy as np
from scipy import ndimage as ndi
from io import BytesIO
from PIL import Image
import struct
N=1501
Z,X=np.mgrid[-15000.:15001.:20.,-15000.:15001.:20.].astype('f')
def smooth(a,b,v):
 t=np.clip((v-a)/(b-a),0,1)
 return t*t*(3-2*t)
def rand(n):
 a=rng.standard_normal(size=(n,n)).astype('f')
 return ndi.zoom(a,N/n,order=3)*1.13
def detail(n,r=.54):
 return sum(rand(2**i*n)*r**i for i in range(6))
def ellipse(x,z,sx,sz):
 return np.hypot((X-x)/sx,(Z-z)/sz)
def blend(a,b,t):
 return a+(b-a)*t
def colors(a,b,u):
 return blend(np.array(a,dtype='f'),np.array(b,dtype='f'),u[:,:,None])
def block(b):
 return struct.pack('<I',len(b))+b
def jpg(data,q):
 buf=BytesIO()
 Image.fromarray(np.uint8(np.clip(data,0,255))).save(buf,format="JPEG",quality=q,optimize=True)
 return block(buf.getvalue())
def make(k):
 global rng
 rng=np.random.default_rng(467130+k)
 relief=detail(10)
 shape=detail(4)
 rock=detail(38)
 cliffs=1-np.minimum(1,np.abs(relief*.77))
 q=rand(700)
 grain=rand(1251)
 if k==1:
  # Strongly dissected polar coastline, frozen plateau and two long glacial troughs.
  f=abs(X-1080*np.sin(Z/2800)) / 12300
  plateau=1100+400*shape+210*rock
  h=(460+1390*cliffs+plateau*.56)*np.clip(f+.08,.08,1.3)+100*relief
  h-=430
  h=blend(h,1620+110*rock+160*shape,smooth(0,2400,-X+Z*.16+relief*500-8400))
  h=blend(h,-102+25*rock,smooth(2700,100,abs(Z+2450-.6*X+680*np.cos(.00063*X)+100*rock)))
  h=blend(h,-192+21*rock,smooth(2500,100,abs(Z-4900+570*np.sin(.001*X)+100*rock)))
  h+=75*np.sin(.001*X+.00065*Z)*np.exp(-f)+15*q
 elif k==2:
  # Asymmetric dunes, terraced sandstone mesas and a meandering deep canyon.
  dist=ellipse(0,0,4800,5500)
  wave=np.sin(.010*X+.005*Z+1.15*rock+2.7*shape)
  sand=(54+60*shape+26*relief+15*wave+6*wave**4)
  table=smooth(-.52,.40,shape*.35+relief*.45+cliffs*.70+np.sin(.00037*Z)*.46)
  steps=sum(smooth(e-.04,e+.04,table)*135. for e in (.45,.64,.84))
  massif=steps+table*149+rock*56+22*q
  h=np.maximum(-4,sand)+smooth(.6,1.68,dist)*np.maximum(0,massif)
  canyon=abs(X+8050+1720*np.sin(.00058*Z)+310*np.cos(.00155*Z)+110*rock)
  h=blend(h,-34+21*shape,smooth(890,450,canyon))
  h=blend(h,6+3*rock,smooth(360,440,canyon)*smooth(680,540,canyon))
  h=blend(h,-33+3*rock,smooth(1.25,.84,ellipse(4800,-5600,1650,820)+.15*relief))
  h+=np.maximum(0,(np.abs(Z)-12000)/3000)*350*cliffs
 elif k==3:
  # South-west jungle, coral island, reef, volcanic caldera, eastern islets.
  cone=ellipse(-9660,-8610,3350,3660)
  h=(1.-cone)*1850+100*rock+130*cliffs
  h-=660*np.exp(-np.power(cone/.193,4))
  h=np.maximum(h,760*(1.-ellipse(-8900,7850,4100,4900))+110*rock+195*cliffs)
  atoll=ellipse(7000,-7000,3750,2780)
  h=np.maximum(h,63-abs(atoll-.86)*370+13*rock+12*shape-86*smooth(0,1,(Z+6200)/950)*smooth(7200,7950,X))
  for x,z,r in [(12120,1240,1850),(10560,2010,940),(-11170,-1320,1920),(4340,5600,1210),(-2220,-11220,880),(13010,-10360,1370),(3270,8640,740)]:
   h=np.maximum(h,325*(1.-ellipse(x,z,r,r*1.14))+rock*38+relief*52)
  h=np.maximum(-113+19*shape+7*rock,h)
  h=np.maximum(h,17+11*rock+4*shape-130*np.maximum(0,ellipse(0,0,2600,3200)-.66))
 else:
  # Peninsula with an urban plain, river, bay, foothills and perimeter ridges.
  dist=ellipse(1280,0,12900,10400)
  h=21+shape*32+rock*6+(375+cliffs*760+rock*103)*smooth(.56,1.08,dist)
  h=blend(h,4+rock*1.3,smooth(0,2300,7600-np.maximum(abs(X-5400),abs(Z+2900))))
  river=abs(X-6230-.25*Z-480*np.cos(Z*.00044)-70*rock)
  h=blend(h,-68+15*relief,smooth(740,250,river))
  bay=ellipse(11400,8550,5300,5000)+.07*relief
  h=blend(h,-108+14*rock,smooth(1.12,.88,bay))
  h=blend(h,-71+16*shape,smooth(4400,1500,abs(Z+2000-650*np.sin(X*.00033)))*smooth(-5000,-9500,X))
 for cx,cz in [(0,0),(-4080,540),(8220,9060)]:
  x=X-cx;z=Z-cz
  if k==3 or k==1:
   beach=31+4*relief+9*shape+10*rock-330*np.maximum(0,ellipse(cx,cz,1800,3250)-.78)
   h=np.maximum(h,beach)
  width=600 if cx==0 else 340
  outer=780 if k==3 else 1380
  flat=np.maximum(abs(x)-width,abs(z)-1830)
  approach=np.maximum(abs(x)-118,abs(z)-2470)
  d=np.minimum(flat,approach)
  h=blend(h,np.minimum(h,np.maximum(0,abs(z)-1900)*.081),smooth(1080,180,abs(x))*smooth(5400,2500,abs(z)))
  h=h*smooth(34,outer,d)
 corridor=np.maximum(abs(X-680)-134,abs(Z)-5690)
 h=blend(h,1.8+1.3*np.sin(Z*.0023),smooth(490,46,corridor)*smooth(1850,2860,abs(Z)))
 # Keep runway, buildings and apron at exact sea-level datum.
 h=np.clip(h,-245,3400)
 gy,gx=np.gradient(h,20.)
 slope=np.hypot(gx,gy)
 diffuse=np.maximum(0,(.429+.875*gx+.227*gy)/np.sqrt(1+slope**2))
 # Horizon occlusion and westward sunlight.
 shadow=np.zeros_like(X)
 for delta in [2,5,12,22,44,68,96,132,180]:
  sample=ndi.shift(h,(delta*.259,delta),order=1,mode='nearest')
  shadow=np.maximum(shadow,np.clip(((sample-h)/(20.*delta)-.48)*2.6,0,1))
 shade=np.clip(.54+diffuse*.92*(1.-shadow*.86)+.05*grain+.027*q,.35,1.42)
 shade*=np.clip(1+(h-ndi.gaussian_filter(h,3))*.0018,.76,1.2)
 if k==1:
  c=colors([88,105,126],[224,238,247],smooth(.68,.175,slope+rock*.14))
  c=blend(c,np.array([100,163,187],'f'),(.52*smooth(140,12,h)*smooth(.4,.1,slope))[:,:,None])
 elif k==2:
  c=colors([203,137,77],[246,209,147],smooth(-1.5,1.67,shape*.47+rock*.35+relief*.5))
  c=blend(c,colors([117,49,32],[174,79,51],np.cos(h*.21+rock)*.5+.5),smooth(.14,.46,slope)[:,:,None])
  c=blend(c,np.array([83,107,48],'f'),smooth(.43,.025,slope)[:,:,None]*smooth(5,-6,h)[:,:,None])
 elif k==3:
  c=colors([25,64,52],[103,147,55],smooth(-1.7,1.8,shape*.47+rock*.56+grain*.25))
  c=blend(c,np.array([72,63,59],'f'),smooth(.53,1.03,slope+h*.00052)[:,:,None])
  c=blend(c,np.array([247,221,175],'f'),smooth(24,0,h+rock*4+q)[:,:,None])
 else:
  c=colors([35,62,38],[137,151,72],smooth(-1.5,1.7,relief+grain*.2))
  streets=(np.mod(X+100,236)>213)|(np.mod(Z+100,236)>213)
  core=smooth(6500,4100,np.maximum(abs(X-5380),abs(Z+2900)))
  c=blend(c,colors([111,113,114],[51,54,58],streets),core[:,:,None])
  c=blend(c,np.array([176,162,136],'f'),smooth(-1, -8,h)[:,:,None])
 for cx,cz in [(0,0),(-4080,540),(8220,9060)]:
  x=X-cx;z=Z-cz
  t=smooth(160,0,np.maximum(abs(x-45)-155,abs(z)-1590))
  c=blend(c,np.array([[212,223,227],[180,132,79],[115,156,64],[91,106,65]][k-1],'f'),t[:,:,None])
 c*=shade[:,:,None]
 depth=np.uint8(np.clip((-12.-h[::3,::3]+6)*2,0,255))
 wet=colors([75,195,192],[18,57,79],smooth(0,76,-h-12))
 chart=blend(c,wet,smooth(-8,-16,h)[:,:,None])
 packed=jpg(ndi.zoom(chart,(480/N,480/N,1),order=1),83)
 grid=np.uint16(np.round((h[::3,::3]+256.)*16))
 packed+=grid.astype('<u2').tobytes()+jpg(c,79)+jpg(depth,81)
 path=Path(f'terrain/zone{k}.bin')
 path.write_bytes(packed)
 print(k,'h',h.min(),h.max(),'size',len(packed),flush=True)
for k in range(1,5):make(k)
