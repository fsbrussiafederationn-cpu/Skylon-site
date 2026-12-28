extends RefCounted
## Compact batches made from coloured geometry. Moving parts get a separate mesh.
const Kit=preload("res://cockpit/shell.gd")
const O=Color("df4f1b")
const W=Color("eef4f3")
const D=Color("183645")
const B=Color("157899")
const Y=Color("ffc65c")
const DARK=Color("111f28")
var paint:=StandardMaterial3D.new()
var glow:=StandardMaterial3D.new()
var scene:Node3D

func _init(parent:Node3D):
    scene=parent
    for m in [paint,glow]:
        m.vertex_color_use_as_albedo=true
        m.cull_mode=BaseMaterial3D.CULL_DISABLED
        m.roughness=.69
    glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED

func place(batch,p:Vector3,label:String,bright:=false):
    var node:MeshInstance3D=batch.finished(scene,label,glow if bright else paint)
    node.position=p
    return node

func village(g,p:Vector3,town:int,final:=false):
    var body=Kit.new()
    var light=Kit.new()
    var color:=B if town==0 else O
    for i in (12 if final else 6):
        var a:=Vector3(float(i%3)*36.,0.,float(floori(i/3.))*31.)
        a.y=g._ground(a+p)-p.y
        body.box(a+Vector3(0,2,0),Vector3(19,10,14),color)
        body.box(a+Vector3(0,7,0),Vector3(21,1,16),W)
        body.box(a+Vector3(5,8,2),Vector3(1,3,1),D)
        body.box(a+Vector3(0,2,7.05),Vector3(3,5,.3),D)
        for side in [-1,1]:
            light.box(a+Vector3(side*5.,3.4,7.1),Vector3(3.2,2,.4),Y)
            body.box(a+Vector3(side*5.,3.4,-7.1),Vector3(4.,2.,.4),D)
    if final:
        if town==0:
            body.tube(Vector3(38,-3,-30),Vector3(38,37,-30),7.,4.,W,12)
            light.ellipsoid(Vector3(38,40,-30),Vector3(5,4,5),Y)
            for i in 3:body.tube(Vector3(38,4+i*12,-30),Vector3(38,8+i*12,-30),6.69-i,6.42-i,O,12)
        else:
            for i in 3:
                var a:=Vector3(40*i,0,-38.)
                body.box(a+Vector3.UP*9,Vector3(34,22,32),W)
                body.ellipsoid(a+Vector3.UP*17,Vector3(18,16,18),B)
                body.box(a+Vector3(0,9,16.3),Vector3(26,17,1),D)
                light.box(a+Vector3(0,20,16.8),Vector3(32,1,1),Y)
    place(body,p,"WinterCamp")
    place(light,p,"KitchenWindows",true)

func marker(p:Vector3,decoy:=false):
    var k:=Kit.new()
    if decoy:
        k.box(Vector3.UP*1.5,Vector3(6,3,5),D)
        k.box(Vector3.UP*3.1,Vector3(6,1,5),Y)
        k.tube(Vector3.ZERO,Vector3.UP*14.,.3,.14,D)
        k.tube(Vector3.UP*11.,Vector3.UP*15.,1.4,.8,O)
    else:
        for i in 2:
            k.tube(Vector3(-3+i*6,0,0),Vector3(-3+i*6,8,0),.21,.19,D)
        k.box(Vector3.UP*6,Vector3(6,3,.18),O)
        k.box(Vector3.UP*6,Vector3(3.,.5,.3),W)
        k.box(Vector3.UP*6,Vector3(.5,2,.3),W)
        k.box(Vector3(0,.15,4),Vector3(8,.3,2),O)
    return place(k,p,"WeatherStation" if decoy else "SignalFlag")

func crack(p:Vector3,seed_id:int):
    # Two shelves with a zigzagging strip of dark water in between.
    var k:=Kit.new()
    for side in [-1,1]:
        var e:=Vector3(side*12.,0,80)
        var a:=Vector3(side*101.,0,66)
        for i in 10:
            var f:=Vector3(sin(i*1.31+seed_id)*11.+side*(7.+5.*cos(i)),0,64.-16.*i)
            var b:=Vector3(side*(94.+12.*cos(i*1.24+seed_id)+7.*sin(i*.46)+side*3.),0,f.z*.81)
            k.quad(e,a,b,f,Color("d4e5e9").lightened((i%3)*.035))
            for pair in [[e,f],[a,b]]:
                k.quad(pair[0],pair[0]+Vector3.DOWN*10.,pair[1]+Vector3.DOWN*10.,pair[1],Color("6497a8"))
            e=f
            a=b
        for i in 5:
            k.ellipsoid(Vector3(side*(27.+18.*cos(i*1.3)),.35,48.-24.*i),Vector3(6,1.8,4),W)
    var obj:MeshInstance3D=place(k,p,"PressureRidge")
    obj.rotation.y=seed_id*.31
    return obj

func lights(pos:Vector3):
    var k:=Kit.new()
    for side in [-1,1]:
        for i in 6:
            var offset:=Vector3(side*47.,0.,i*62.)
            k.tube(offset,offset+Vector3.UP*1.,3.,3.,D,9)
            k.tube(offset+Vector3.UP,offset+Vector3.UP*5.,2.8,.2,O,7)
            k.tube(offset+Vector3.UP*1.2,offset+Vector3.UP*3.5,2.9,1.,Y,8)
    return place(k,pos,"SignalFires",true)

func person(p:Vector3):
    var k:=Kit.new()
    for s in [-1,1]:
        k.beam(Vector3(.19*s,.07,0),Vector3(.13*s,.98,0),.25,.25,D)
        k.beam(Vector3(.19*s,1.32,0),Vector3(.54*s,1.86,0),.22,.21,O)
        k.ellipsoid(Vector3(.53*s,1.9,0),Vector3(.12,.12,.14),D)
    k.ellipsoid(Vector3.UP*1.14,Vector3(.3,.4,.24),O)
    k.ellipsoid(Vector3.UP*1.62,Vector3(.18,.21,.19),Y)
    k.box(Vector3(0,1.61,.14),Vector3(.28,.11,.14),D)
    return place(k,p,"Survivor")

func truck(p:Vector3):
    var k:=Kit.new()
    k.box(Vector3(0,.8,0),Vector3(2.4,.6,6),D)
    k.box(Vector3(0,1.96,.97),Vector3(2.6,2.,4.),W)
    k.box(Vector3(0,1.5,-1.96),Vector3(2.5,1.4,1.76),O)
    k.box(Vector3(0,2.05,-2.16),Vector3(2.28,.68,1.48),D)
    k.box(Vector3(0,2.49,-1.96),Vector3(2.54,.19,1.98),W)
    k.box(Vector3(0,2.7,-2),Vector3(1.82,.22,.45),B)
    for s in [-1,1]:
        k.box(Vector3(1.31*s,1.72,.97),Vector3(.1,.45,4.),O)
        k.box(Vector3(1.31*s,2.33,.97),Vector3(.1,.5,.5),B)
        for z in [-2.,.9,2.25]:
            k.tube(Vector3(.94*s,.57,z),Vector3(1.37*s,.57,z),.58,.58,DARK,10)
            k.tube(Vector3(1.37*s,.57,z),Vector3(1.39*s,.57,z),.28,.28,W)
    # Recessed windows, roof beacon, skid rails and step boards.
    k.box(Vector3(0,1.65,-2.89),Vector3(2.46,.56,.14),O)
    k.box(Vector3(0,1.,-2.95),Vector3(2.6,.22,.21),D)
    k.box(Vector3(0,1.38,-2.92),Vector3(1.48,.53,.13),DARK)
    for i in 4:k.box(Vector3(0,1.18+i*.105,-3.),Vector3(1.46,.039,.08),D)
    k.box(Vector3(0,3.04,1.16),Vector3(2.,.13,3.25),D)
    for i in 9:k.box(Vector3(0,3.15,-.3+.36*i),Vector3(2.,.12,.08),W)
    for s in [-1,1]:
        k.box(Vector3(s*1.225,2.1,-1.91),Vector3(.15,.55,1.35),DARK)
        k.box(Vector3(s*1.235,2.08,-1.96),Vector3(.18,.42,1.1),D)
        k.box(Vector3(s*.95,1.39,-2.99),Vector3(.43,.29,.12),Y)
        k.box(Vector3(s*1.31,.84,-.81),Vector3(.33,.13,.89),DARK)
        k.box(Vector3(s*1.34,2.4,.15),Vector3(.1,.56,1.22),D)
        k.box(Vector3(s*1.34,2.4,1.9),Vector3(.1,.56,1.58),D)
        k.box(Vector3(s*1.48,2.,-2.48),Vector3(.18,.41,.13),D)
        k.beam(Vector3(s*1.36,2.29,-2.22),Vector3(s*1.48,2.19,-2.48),.06,.08,D)
        k.box(Vector3(s*.83,2.74,-2.),Vector3(.26,.26,.45),Y)
    return place(k,p,"Patrol")

func launch_boat(p:Vector3,raft:=false):
    var k:=Kit.new()
    var ends:=[Vector3(-1.9,.26,4.),Vector3(1.9,.26,4.),Vector3(1.9,.26,-2.4),Vector3(0,.26,-5.4),Vector3(-1.9,.26,-2.4)]
    for i in ends.size():
        k.tube(ends[i-1],ends[i],.42,.42,O)
        k.cap(Vector3.UP*.15,ends[i-1],ends[i],Vector3.UP,D)
    if raft:
        k.box(Vector3(0,-.48,.65),Vector3(3.9,1.21,6.6),D)
        k.tube(Vector3(1.3,0,-1.7),Vector3(1.3,3.8,-1.7),.052,.052,D)
        k.box(Vector3(1.71,3.45,-1.7),Vector3(.88,.52,.06),O)
        for end in ends:
            k.ellipsoid(end,Vector3(.43,.43,.43),Y)
    if not raft:
        k.box(Vector3(0,1.,-.6),Vector3(2.5,1.5,3.),W)
        k.box(Vector3(0,1.95,-.6),Vector3(2.35,.8,2.94),D)
        k.box(Vector3(0,2.47,-.6),Vector3(2.78,.18,3.35),O)
        k.tube(Vector3.UP*2.,Vector3.UP*3.8,.12,.08,W)
        k.ellipsoid(Vector3.UP*3.9,Vector3(.22,.23,.22),Y)
        for s in [-1,1]:
            k.box(Vector3(s*.94,.44,3.96),Vector3(.78,1.65,1.08),DARK)
            for i in 4:
                k.tube(Vector3(s*1.73,.4,3.8-i*2),Vector3(s*1.73,1.06,3.8-i*2),.049,.049,W)
            k.tube(Vector3(s*1.73,1.06,3.8),Vector3(s*1.73,1.06,-2.2),.049,.049,W)
            k.tube(Vector3(s*1.73,1.06,-2.2),Vector3(0,1.06,-5.15),.049,.049,W)
            k.box(Vector3(s*1.14,1.97,-.66),Vector3(.11,.87,.11),W)
            k.box(Vector3(s*.21,2.03,-2.06),Vector3(.058,.81,.19),W)
            k.box(Vector3(s*1.1,2.69,-1.75),Vector3(.29,.2,.3),Y)
        k.tube(Vector3(0,2.7,.1),Vector3(0,3.53,.1),.065,.054,D)
        k.box(Vector3(0,3.39,.1),Vector3(1.65,.18,.22),D)
        k.ellipsoid(Vector3(0,2.77,.57),Vector3(.27,.37,.31),B)
    var ship:MeshInstance3D=place(k,p,"Raft" if raft else "Lifeboat")
    if raft:ship.scale*=.62
    return ship

func heli(p:Vector3):
    var k:=Kit.new()
    k.ellipsoid(Vector3.ZERO,Vector3(1.9,1.74,4.2),O,Basis.IDENTITY,14)
    k.ellipsoid(Vector3(0,.21,-2.57),Vector3(1.5,1.23,1.97),D,Basis.IDENTITY,12)
    k.tube(Vector3(0,0,2),Vector3(0,1.1,10.),1.17,.23,W)
    k.box(Vector3(0,1.4,9.3),Vector3(.23,3.,1.3),O,Basis(Vector3.RIGHT,.29))
    k.box(Vector3(0,1,8.2),Vector3(3.8,.22,1.),O)
    k.tube(Vector3(0,1.,0),Vector3(0,2.53,0),.19,.18,D)
    for s in [-1,1]:
        k.box(Vector3(s*1.79,0.,0),Vector3(.15,1.72,2.34),D)
        k.tube(Vector3(s*1.4,-2,-2.9),Vector3(s*1.4,-2,2.9),.139,.139,D)
        for z in [-1.,1.]:
            k.beam(Vector3(s*1.4,-2,z),Vector3(s,-1,z),.17,.16,W)
        k.box(Vector3(s*1.885,.35,-.3),Vector3(.05,.81,1.32),DARK)
        k.box(Vector3(s*1.83,.77,1.73),Vector3(.12,.24,1.16),W)
        k.ellipsoid(Vector3(s*.81,1.4,.68),Vector3(.7,.43,1.93),D)
        k.tube(Vector3(s*.91,1.41,.84),Vector3(s*.91,1.49,2.87),.35,.24,DARK)
        k.tube(Vector3(s*1.41,-1.1,-.38),Vector3(s*2.19,-.75,-.38),.08,.08,W)
        k.ellipsoid(Vector3(s*2.21,-.74,-.38),Vector3(.11,.13,.11),Y)
    k.beam(Vector3(0,1.58,-1.4),Vector3(0,.35,-4.58),.14,.11,O)
    k.beam(Vector3(0,-1.44,-1.73),Vector3(0,.35,-4.58),.14,.11,O)
    k.ellipsoid(Vector3(0,-1.22,-2.73),Vector3(.37,.37,.38),Y)
    var node=place(k,p,"Helicopter")
    k=Kit.new()
    for i in 4:
        var rot:=Basis(Vector3.UP,PI*.5*i)
        k.box(rot*Vector3(0,0,4.2),Vector3(.33,.07,8.4),D,rot)
        k.box(rot*Vector3(0,0,8.2),Vector3(.4,.1,.56),Y,rot)
    k.finished(node,"Rotor",paint).position.y=2.53
    k=Kit.new()
    for i in 3:
        var rot:=Basis(Vector3.RIGHT,TAU*i/3.)
        k.box(rot*Vector3(0,0,.62),Vector3(.07,.22,1.26),D,rot)
    k.finished(node,"Tail",paint).position=Vector3(.24,1.3,9.52)
    k=Kit.new()
    k.tube(Vector3.ZERO,Vector3.DOWN,.06,.06,D)
    k.finished(node,"Line",paint).position.x=1.6
    return node

func track(g,p:Vector3,dest:Vector3,method:int)->PackedVector3Array:
    var path:=PackedVector3Array()
    var k:=Kit.new()
    for i in 41:
        var t:=i*.025
        var a:=p.lerp(dest,t)
        if method==0:
            a.x+=sin(TAU*t)*21.
            a.y=g._ground(a)+.11
            if i>0:k.beam(path[-1],a,5.6,.18,Color("657582"))
        elif method==2:
            a.y=maxf(a.y+(1.-t)*42.,g._ground(a)+32.)
        path.append(a)
    if method==0:place(k,Vector3.ZERO,"SnowRoute")
    if method==1:
        k.box(p+Vector3(12,.6,1),Vector3(21,1.2,5),D)
        for i in 4:k.box(p+Vector3(6+i*5,0,1),Vector3(1,11,1.),O)
        place(k,Vector3.ZERO,"Pier")
    return path
