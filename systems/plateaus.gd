extends RefCounted
# Small clearings in the fictional regions. Centres are inside tiles, so
# boundaries stay intact even when neighbouring tiles have different LODs.
const LOTS:=[
 [Vector3(-750,34,-3750),Vector3(-8250,2601,2250),Vector3(6750,12,5250),Vector3(2250,1894,-8250)],
 [Vector3(750,130,-6750),Vector3(-6750,1063,-750),Vector3(5250,56,6750),Vector3(2250,295,-8250)],
 [Vector3(-750,58,-3750),Vector3(-6750,674,2250),Vector3(3750,430,5250),Vector3(3750,532,-9750)],
 [Vector3(3750,5,-5250),Vector3(-6750,24,3750),Vector3(3750,9,6750),Vector3(3750,30,-8250)],
 [Vector3(-750,5,-3750),Vector3(-6750,140,2250),Vector3(5250,2,5250),Vector3(2250,5,-8250)]]
static func prepare(region:int,x:int,z:int,n:int,data:PackedFloat32Array):
    var at:=Vector2(x*1500-14250,z*1500-14250)
    for p:Vector3 in LOTS[region]:
        if p.x!=at.x or p.z!=at.y:continue
        for j in n:
            for i in n:
                var a:=(Vector2(i,j)*(1500./(n-1))-Vector2(750,750)).abs()
                var t:=smoothstep(335.,708.,maxf(a.x,a.y))
                data[i+n*j]=lerpf(p.y,data[i+n*j],t)
        return
