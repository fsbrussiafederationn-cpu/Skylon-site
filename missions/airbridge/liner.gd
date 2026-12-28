extends Node3D
## Original civilian twinjet for the long-haul mission. Coordinates in
## metres with the nose along -Z. All rigid details share one render batch.
const Kit=preload("res://cockpit/shell.gd")
const PEARL:=Color("f7f6ed")
const GREY:=Color("afbcca")
const DARK:=Color("122a50")
const BLUE:=Color("285493")
const GLASS:=Color("26384b")
const STEEL:=Color("6d8497")
const COPPER:=Color("dda852")
const SECTIONS:=[
    Vector3(-21.,-.44,.06),Vector3(-20.62,-.38,.66),Vector3(-19.75,-.24,1.12),
    Vector3(-18.64,-.10,1.53),Vector3(-17.58,-.02,1.83),Vector3(-15.53,0.,1.98),
    Vector3(11.25,0.,1.98),Vector3(14.55,.19,1.73),Vector3(17.5,.54,1.24),
    Vector3(20.3,.99,.59),Vector3(21.25,1.12,.29),Vector3(21.46,1.15,.16)]
var mesh:MeshInstance3D
var lights:Array[MeshInstance3D]=[]
var _time:=0.

func _ring(s:Vector3,a:float)->Vector3:
    return Vector3(cos(a)*s.z,s.y+sin(a)*s.z,s.x)

func _fuselage(k):
    for i in SECTIONS.size()-1:
        var a:Vector3=SECTIONS[i]
        var b:Vector3=SECTIONS[i+1]
        for j in 28:
            var u:=j*TAU/28.
            var v:=(j+1)*TAU/28.
            var col:=GREY if j>=16 and j<=25 else PEARL
            if j in [15,26]:col=BLUE
            if j in [16,25]:col=DARK
            if i>=9:col=DARK
            var slope:=(a.z-b.z)/(b.x-a.x)
            k.smooth(_ring(a,u),_ring(a,v),_ring(b,v),_ring(b,u),Vector3(cos(u),sin(u),slope).normalized(),Vector3(cos(v),sin(v),slope).normalized(),col)
    k.tube(Vector3(0,1.15,21.4),Vector3(0,1.15,21.57),.17,.12,GLASS)
    for sign_ in [-1,1]:
        for j in 38:
            if j in [0,16,17,36,37]:continue
            k.box(Vector3(sign_*1.97,.27,-15.+j*.692),Vector3(.034,.32,.205),GLASS)
        for z in [-15.,-3.85,-3.18,10.36]:
            k.box(Vector3(sign_*1.986,-.04,z),Vector3(.034,1.34,.59),STEEL)
            k.box(Vector3(sign_*2.005,-.04,z),Vector3(.018,1.26,.51),PEARL)
            k.box(Vector3(sign_*2.022,.24,z),Vector3(.02,.24,.14),GLASS)
        for j in 3:
            var a:Vector3=[Vector3(.045,.65,-19.58),Vector3(.80,.63,-19.16),Vector3(1.34,.61,-18.54)][j]
            var b:Vector3=[Vector3(.78,.63,-19.21),Vector3(1.33,.61,-18.61),Vector3(1.7,.60,-17.80)][j]
            a.x*=sign_
            b.x*=sign_
            k.quad(a,b,b+Vector3(-.14*sign_,.40,.33),a+Vector3(-.066*sign_,.40,.33),GLASS)
        k.box(Vector3(1.986*sign_,-.33,-1.7),Vector3(.018,.056,26.8),COPPER)
    k.ellipsoid(Vector3(0,1.96,2.4),Vector3(.42,.18,1.),PEARL)

func _panel(k,a:Vector3,b:Vector3,c:Vector3,d:Vector3,thick:float,col:Color):
    var lift:=Vector3.UP*thick
    if (b-a).cross(c-a).y<0.:
        var tmp:=a
        a=b
        b=tmp
        tmp=c
        c=d
        d=tmp
    k.quad(a,b,c,d,col)
    k.quad(d-lift,c-lift,b-lift,a-lift,STEEL)
    k.quad(a-lift,b-lift,b,a,GREY)
    k.quad(b-lift,c-lift,c,b,GREY)
    k.quad(c-lift,d-lift,d,c,GREY)
    k.quad(d-lift,a-lift,a,d,GREY)

func _wing(k,s:float):
    var row:=[Vector3(1.12,-.60,-5.45),Vector3(5.85,-.22,-2.36),Vector3(13.45,.41,2.63),Vector3(17.83,1.05,5.23),Vector3(18.47,3.4,6.83)]
    var chord:=[10.2,6.34,2.96,1.52,.62]
    for j in 4:
        var a:Vector3=row[j]
        var b:Vector3=row[j+1]
        a.x*=s
        b.x*=s
        var c:Vector3=b+Vector3.BACK*chord[j+1]
        var d:Vector3=a+Vector3.BACK*chord[j]
        _panel(k,a,b,c,d,[.43,.25,.115,.05][j],PEARL if j<3 else BLUE)
        if j==3:
            k.beam(a.lerp(b,.68),d.lerp(c,.68),.105,.14,COPPER)
        else:
            k.beam(a,b,.10,.10,GREY)
            k.beam(a.lerp(d,.76),b.lerp(c,.76),.05,.05,STEEL)
            k.beam(a.lerp(d,.1),b.lerp(c,.1),.033,.048,GREY)
            k.ellipsoid(c+Vector3(0,-.17,-.37),Vector3(.12,.12,.97),GREY)
    _panel(k,Vector3(.49*s,1.0,12.9),Vector3(7.5*s,1.99,17.42),Vector3(7.5*s,2.04,18.75),Vector3(.49*s,1.06,18.95),.19,GREY)
    var center:=Vector3(s*5.7,-1.93,-3.54)
    k.box(center+Vector3(0,1.,1.),Vector3(.43,1.17,2.54),STEEL)
    var barrel:=[Vector3(-2.07,1.16,0),Vector3(-1.88,1.30,0),Vector3(-.87,1.34,0),Vector3(.74,1.13,0),Vector3(1.16,.90,0),Vector3(1.37,.79,0),Vector3(1.97,.4,0)]
    for j in barrel.size()-1:
        var a:Vector3=barrel[j]
        var b:Vector3=barrel[j+1]
        k.tube(center+Vector3.BACK*a.x,center+Vector3.BACK*b.x,a.y,b.y,[GREY,DARK,BLUE,DARK,STEEL,GLASS][j],20,false)
    k.tube(center-Vector3.BACK*2.08,center-Vector3.BACK*2.1,1.1,1.07,Color("141c2c"),22)
    k.tube(center+Vector3.BACK*1.98,center+Vector3.BACK*2.24,.39,.17,STEEL,14)
    for j in 16:
        var a:=TAU*j/16.
        var start:=center-Vector3.BACK*2.13
        k.beam(start,start+Vector3(cos(a),sin(a),0),.02,.024,STEEL)

func _ready():
    name="Boeing1383"
    var kit=Kit.new()
    _fuselage(kit)
    for s in [-1.,1.]:
        _wing(kit,s)
        var x:float=.15*s
        var a:=Vector3(x,1.45,9.5)
        var b:=Vector3(x,7.89,17.62)
        var c:=Vector3(x,7.82,20.07)
        var d:=Vector3(x,1.45,19.12)
        kit.quad(a,b,c,d,DARK)
        var out:=Vector3(.014*s,0.,0.)
        kit.quad(a.lerp(b,.22)+out,b+out,c+out,d.lerp(c,.64)+out,BLUE)
        kit.quad(a.lerp(b,.33)+out*2,a.lerp(b,.41)+out*2,d.lerp(c,.85)+out*2,d.lerp(c,.74)+out*2,PEARL)
        kit.quad(a.lerp(b,.22)+out*2,a.lerp(b,.27)+out*2,d.lerp(c,.68)+out*2,d.lerp(c,.60)+out*2,COPPER)
        kit.beam(a,b,.3,.2,STEEL)
        kit.beam(c,d,.3,.16,BLUE)
        kit.beam(b,c,.3,.17,DARK)
    var mat:=StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo=true
    mat.vertex_color_is_srgb=true
    mat.roughness=.53
    mat.metallic=.08
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    mesh=kit.finished(self,"Boeing",mat)
    for i in 3:
        var lit:=StandardMaterial3D.new()
        lit.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
        lit.albedo_color=[Color("ff493a"),Color("53ffb2"),Color("ffefcd")][i]
        var beacon=Kit.new()
        beacon.ellipsoid([Vector3(-17.9,1.2,5.46),Vector3(17.9,1.2,5.46),Vector3(0.,2.15,1.45)][i],Vector3.ONE*.225,Color.WHITE)
        lights.append(beacon.finished(self,"Beacon"+str(i),lit))

func blink(dt:float):
    _time=fmod(_time+dt,1.36)
    lights[2].visible=_time<.11 or (_time>.26 and _time<.315)
