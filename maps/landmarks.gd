extends Node3D
## Static pieces use the region's spatial batches. Moving pieces are rigid,
## single-surface groups, with instance buffers for repeated moving objects.
const Kit=preload("res://cockpit/shell.gd")
const STEEL:=Color("627580")
const PALE:=Color("e9decb")
const INK:=Color("1e3244")
const RED:=Color("bf4931")
const GOLD:=Color("ffb448")
const GLASS:=Color("72afb8")
const Y:=Vector3.UP
const X:=Vector3.RIGHT
const Z:=Vector3.BACK
var r
var metal:=StandardMaterial3D.new()
var movers:=MultiMesh.new()
var main:Node3D
var secondary:Node3D
var leaves:Array=[]
var t:=0.
var delay:=0.
var _ship_time:=0.
var _sun:=Vector3.ZERO
var _focus:=PackedVector3Array()

func build(region):
    r=region
    name="LivingLandmarks"
    metal.vertex_color_use_as_albedo=true
    metal.vertex_color_is_srgb=true
    metal.roughness=.65
    match r.region:
        0:_alpine()
        1:_polar()
        2:_desert()
        3:_coast()
        4:_city()
    tick(0.,_focus[0])

func _moving(kit,title:String,p:=Vector3.ZERO):
    var m=kit.finished(self,title,metal)
    m.position=p
    m.visibility_range_end=7300.
    m.visibility_range_end_margin=250.
    return m

func _instances(kit,title:String,count:int):
    var node:=MultiMeshInstance3D.new()
    var source=_moving(kit,"Template")
    movers.transform_format=MultiMesh.TRANSFORM_3D
    movers.mesh=source.mesh
    movers.instance_count=count
    source.free()
    node.name=title
    node.multimesh=movers
    node.material_override=metal
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    node.visibility_range_end=7200.
    add_child(node)

func _alpine():
    _focus.append(r._cable[9])
    var car:=Kit.new()
    car.box(Y*-6.,Vector3(.68,12,.68),STEEL)
    car.box(Y*-11.,Vector3(10,1,7.3),PALE)
    car.box(Y*-13.,Vector3(9.7,3.8,7.),INK)
    car.box(Y*-16.,Vector3(9.7,2.4,7.),RED)
    for dx in [-4.6,0.,4.6]:car.box(Vector3(dx,-13,0),Vector3(.36,4,7.16),RED)
    _instances(car,"Gondolas",24)
    var a:Vector3=r._site(7470.,-2940.)
    _focus.append(a)
    r.features["Обсерватория"]=a
    var station:=Kit.new()
    station.tube(Y*-128.,Y*8.,57.,53.,Color("596370"),24)
    station.tube(Y*7.,Y*14.,58.,58.,STEEL,28)
    station.tube(Y*14.,Y*67.,43.,43.,PALE,28)
    for h in [20.,37.,54.]:
        station.tube(Y*h,Y*(h+6.),44.,44.,INK,28)
        station.tube(Y*(h-.2),Y*(h+1.),46.,46.,STEEL,28)
    for i in 32:
        var arm:=X.rotated(Y,TAU*i/32.)*43.8
        station.beam(arm+Y*14.,arm+Y*62.,.8,1.3,PALE)
        station.beam(arm*1.28+Y*14.,arm*1.28+Y*18.,.38,.38,STEEL)
        station.beam(arm*1.28+Y*18.,arm.rotated(Y,TAU/32.)*1.28+Y*18.,.35,.35,STEEL)
    station.tube(Y*63.,Y*68.,49.,49.,STEEL,28)
    station.tube(Y*68.,Y*69.,48.,48.,INK,28)
    _moving(station,"Pavilion",a)
    r._register(a,Vector3(80,214,80))
    var cap:=Kit.new()
    # Revolve an open dome, leaving a gap between shutter rails.
    for i in 12:
        var phi:=PI*.5*i/12.
        var theta:=PI*.5*(i+1.)/12.
        cap.tube(Y*46.*sin(phi),Y*46.*sin(theta),46.*cos(phi),maxf(.05,46.*cos(theta)),PALE,28,false)
        var angle:=PI*.5*(i+.5)/12.
        var b:=Basis(X,-angle)
        cap.box(b*Z*46.,Vector3(14,6.6,2.),INK,b)
        for side in [-8.,8.]:
            cap.box(b*Z*46.+X*side,Vector3(2.,6.6,3.),STEEL,b)
    cap.tube(Vector3(0,8,8),Vector3(0,39,47),6,5,STEEL,12)
    cap.tube(Vector3(0,38,46),Vector3(0,40,48),5.5,5.5,INK,12)
    main=_moving(cap,"Observatory",a+Y*69)
    for side in [-1,1]:
        var annex:=a+Vector3(side*63,-37,-16)
        r._block(annex,Vector3(40,117,49),PALE,.67)
        r._solid(annex+Y*22,Vector3(44,2,52),STEEL)

func _gondolas():
    for i in 24:
        var k:=fposmod(i*38./24.+t*.062,38.)
        var lane:=-12. if k>=19. else 12.
        if k>=19.:k=38.-k
        var j:=mini(18,floori(k))
        var p:Vector3=r._cable[j].lerp(r._cable[j+1],k-j)
        var sway:=Basis(X,sin(t*.9+i)*.037)
        movers.set_instance_transform(i,Transform3D(sway,p+Z*lane))

func _column(kit,center:Vector3,wide:Vector3,base:Color,top:Color,index:int):
    # Uneven cross-sections keep the shoreline from repeating at every crag.
    var n:=11
    var prev:=PackedVector3Array()
    for i in 7:
        var q:=i/6.
        var line:=PackedVector3Array()
        for j in n:
            var phi:=j*TAU/n+index*.17
            var noise:=sin(j*3.47+index*2.7)*.15+sin(j*7.78+q*3.+index)*.10
            var radius:=1.29-q*.39+noise
            var v:=Vector3(radius*cos(phi),q-.5+.056*sin(phi*4+q+index)+.03*sin(phi*2+index),-radius*sin(phi))
            line.append(center+v*wide)
        for j in n:
            var k:=(j+1)%n
            if prev:
                var tint:=base.lerp(top,smoothstep(.82,.99,q))
                tint=tint.darkened(.11+.09*sin(index+phi_hash(j,i)))
                kit.quad(prev[j],prev[k],line[k],line[j],tint)
            if i==6:
                var high:=center+Y*wide.y*.53
                kit.cap(line[j],line[k],high,Y,top)
        prev=line

func phi_hash(j:int,i:int)->float:
    return j*1.78+i*.48

func _cliff(kit,title:String,point:Vector3):
    var rock=_moving(kit,title,point)
    var mat:=ShaderMaterial.new()
    mat.shader=preload("res://maps/cliff.gdshader")
    mat.set_shader_parameter("grain",preload("res://terrain/grain.png"))
    rock.material_override=mat

func _polar():
    var a:Vector3=r._site(1530,-760)
    _focus.append(a)
    r.features["Зимовка"]=a
    for j in 3:
        var cabin:Vector3=r._site(1610+52*j,-770.)
        r._block(cabin+Y*4,Vector3(41,35,27),RED,.66)
        r._solid(cabin+Y*22,Vector3(44,3,29),PALE)
        r._beam(cabin+Y*21,cabin+Y*42,1.,STEEL)
    # A lit greenhouse with a ribbed pitched roof.
    for row in 2:
        var pad:Vector3=r._site(1540+48*row,-846)
        r._block(pad-Y*10.,Vector3(46,29,100),STEEL)
        r._solid(pad+Y*10.,Vector3(39,12,95),Color("589c92"),.67)
        for side in [-1,1]:
            var b:=Basis(Z,side*-.49)
            var roof:=pad+Vector3(side*10,21,0)
            r._solid(roof,Vector3(23,1.,96),Color("8fcfb4"),.94,0,b)
            for i in range(-46,47,8):r._solid(roof+Z*i,Vector3(24,2.4,.85),STEEL,0.,0,b)
    for i in 4:
        var p:Vector3=r._site(1610+29*i,-822.)
        r._solid(p+Y*3,Vector3(10,5,19),GOLD)
        r._solid(p+Vector3(0,7,-4),Vector3(9,4,8),INK)
        for j in [-5,5]:r._solid(p+Vector3(j,1.6,0),Vector3(3.2,4,21),INK)
    var origin:=Vector3(1800,-12,-5090)
    _focus.append(origin)
    r.features["Ледопад"]=origin
    var glacier:=Kit.new()
    for i in range(-8,9):
        var h:float=182.+43.*cos(i*2.7)
        var p:=origin+Vector3(i*53.,h*.5-45,-58-21*sin(i*.8))
        _column(glacier,p-origin,Vector3(51,h,109),Color("96c9dd"),Color("f4faff"),i)
        r._register(p,Vector3(52,h,142))
    _cliff(glacier,"Glacier",origin)
    var berg:=Kit.new()
    for i in range(-2,3):
        var h:float=99.+23.*cos(3.*i)
        _column(berg,X*i*18.+Y*24.,Vector3(22,h+15,28),Color("a7d6ed"),PALE,i)
    main=_moving(berg,"IceShelf",origin+Z*64)
    var wave:=Kit.new()
    for i in 30:
        var start:Vector3=Z.rotated(Y,(i-15)*.086)*98.
        var finish:Vector3=Z.rotated(Y,(i-14)*.086)*98.
        wave.beam(start,finish,6.+2.*sin(i),2.,Color("b1edf0"))
    secondary=_moving(wave,"Breaker",origin+Z*76)

func _desert():
    var a:Vector3=r._site(-5850,-1350)
    _focus.append(a)
    r.features["Старый город"]=a
    # Build small terraces stepped down the valley, preserving the slopes.
    var sand:=Color("ce9d67")
    for x in range(-3,4):
        for z in range(-4,5):
            if x==0 or z==0:continue
            var p:Vector3=r._site(a.x+x*62,a.z+z*60)
            var h:=18.+11.*sin(x+z*4.2)
            r._block(p+Y*(h*.5-23.),Vector3(48,h+46.,42),sand,.42)
            for k in 6:
                var q:=p+Vector3(-19+7*k,h,19.)
                r._solid(q,Vector3(7,7.+5.*cos(k+z),4),sand)
            r._solid(p+Y*(h+.2),Vector3(36,.4,32),Color("865338"))
            if (x*z)%3==0:
                r._solid(p+Y*(h+9.),Vector3(22,18,22),PALE,0.,1)
                r._solid(p+Y*(h+18.),Vector3(22,21,22),sand,0.,4)
    for x in [-23,23]:
        for i in range(-7,8):
            var p:Vector3=r._site(a.x+x,a.z+i*29)
            r._solid(p+Y*14,Vector3(9,60,9),PALE,.4,1)
            r._solid(p+Y*43,Vector3(12,5,12),sand)
    _focus.append(r.features["Гелиос"])
    var panel:=Kit.new()
    panel.box(Vector3.ZERO,Vector3(20,19,1.),Color("88b9d1"))
    panel.box(Z*.6,Vector3(1.,19,.4),PALE)
    panel.box(Z*.6,Vector3(20,1.,.4),PALE)
    _instances(panel,"Heliostats",r._panels.size())

func _reflect():
    var sun:Vector3=r._sun.basis.z
    if _sun.distance_squared_to(sun)<.00015:return
    _sun=sun
    for i in r._panels.size():
        var pos:Vector3=r._panels[i]
        var n:Vector3=(sun+(r.features["Гелиос"]+Y*208.-pos).normalized()).normalized()
        var b:=Basis.looking_at(-n,Y if absf(n.y)<.999 else X)
        movers.set_instance_transform(i,Transform3D(b,pos))

func _boat():
    var ship:=Kit.new()
    ship.box(Vector3.ZERO,Vector3(26,9,78),RED)
    ship.box(Y*4.,Vector3(27,3,80),INK)
    ship.box(Y*7.,Vector3(25,4,79),PALE)
    for i in [-1,1]:
        ship.box(Vector3(11*i,12,0),Vector3(3,10,57),PALE)
        ship.box(Vector3(12*i,14,0),Vector3(1.2,4,48),INK)
        ship.box(Vector3(10*i,21,18),Vector3(5,14,6),RED)
    ship.box(Y*18.,Vector3(26,2,53),GLASS)
    ship.box(Vector3(0,21,-4),Vector3(24,6,34),PALE)
    ship.box(Vector3(0,22,-19),Vector3(25,3,5),INK)
    ship.tube(Y*24.,Y*37.,1.4,.45,STEEL)
    for i in range(-11,12,2):
        ship.box(Vector3(i,22,-21.5),Vector3(.32,3.8,.44),PALE)
    for side in [-1,1]:
        for j in range(-26,29,4):
            ship.box(Vector3(side*12.35,14,j),Vector3(.63,5,.70),PALE)
            ship.box(Vector3(side*12.55,9,j),Vector3(.43,1.6,.6),INK)
        ship.box(Vector3(side*12,18,-1),Vector3(2,1.5,55),GOLD)
        for z in range(-36,38,5):
            ship.box(Vector3(side*12,10,z),Vector3(.35,2.1,.35),PALE)
        ship.box(Vector3(side*12,11,0),Vector3(.3,.4,75),PALE)
    ship.box(Y*32.,Vector3(14,.85,.85),STEEL)
    var node=_moving(ship,"Ferry")
    var wake:=Kit.new()
    for side in [-1,1]:
        for i in 17:
            var fr:=Vector3((12+i*1.8)*side,1.,37+i*6)
            wake.beam(fr,fr+Vector3(1.8*side,0,6),4.-i*.2,.2,Color("ade1df"))
    var wash:=wake.finished(node,"Swell",metal)
    wash.visible=false
    node.add_to_group("sonic_ferry")
    return node

func _coast():
    var p:=Vector3(3180,-12,4730)
    _focus.append(p)
    r.features["Водопад"]=p
    var cliff:=Kit.new()
    for j in range(-6,7):
        var h:=185.+39.*cos(j*1.35)
        var base:=p+Vector3(absf(j)*15+30,h*.5-42,j*32)
        _column(cliff,base-p,Vector3(121,h,34),Color("644d47"),Color("61813b"),j)
        r._register(base,Vector3(205,h,31))
        for i in 2:
            var root:=base+Vector3(35.*sin(j),h*.51,j*2.45-i*18.)
            if absi(j)>2:r._palm(root)
    _cliff(cliff,"SeaCliffs",p)
    var spray:=Kit.new()
    for j in range(-4,5):
        var x:float=-106.+absf(j)*2.5
        var a:=Vector3(x,188,j*6)
        var b:=Vector3(x-16,92,j*6)
        var d:=Vector3(x-41,-1,j*6)
        r._beam(p+a,p+a+X*105.,8.,GLASS)
        r._beam(p+a,p+b,8.,Color("99dbe1"))
        r._beam(p+b,p+d,10.,GLASS)
        spray.ellipsoid(Vector3(j*6,2.,13.*sin(j*3.1)),Vector3(31,7,29),Color("c2fbf9"))
    secondary=_moving(spray,"Foam",p-X*140.)
    var mist:=MultiMeshInstance3D.new()
    var plane:=QuadMesh.new()
    plane.size=Vector2(45.,39.)
    var sheet:=ShaderMaterial.new()
    sheet.shader=preload("res://maps/mist.gdshader")
    sheet.set_shader_parameter("grain",preload("res://terrain/grain.png"))
    mist.material_override=sheet
    mist.multimesh=MultiMesh.new()
    mist.multimesh.transform_format=MultiMesh.TRANSFORM_3D
    mist.multimesh.mesh=plane
    mist.multimesh.instance_count=22
    for j in 22:
        var offset:=Vector3(27*cos(j*2.7),15.+j*.8,29*sin(j*.47))
        mist.multimesh.set_instance_transform(j,Transform3D(Basis.IDENTITY,offset))
    secondary.add_child(mist)
    mist.visibility_range_end=3800.
    mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var flecks:=Kit.new()
    flecks.ellipsoid(Vector3.ZERO,Vector3(2.2,6.,2.),Color("f4ffff"))
    _instances(flecks,"Spindrift",62)
    for sign_z in [-1,1]:
        var end:=Vector3(3780,-5,3850 if sign_z==1 else -4890)
        r._block(end+Z*sign_z*220.,Vector3(57,21,425),STEEL)
        r._solid(end+Y*2.+Z*sign_z*220.,Vector3(3,18,425),GOLD)
        for side in [-24,24]:
            r._beam(end+X*side-Y*7+Z*sign_z*15,end+X*side+Y*26+Z*sign_z*15,3.,PALE)
    main=_boat()
    r.features["Переправа"]=Vector3(3780,-12,-4890)
    var ramp:=Kit.new()
    ramp.box(Vector3(0,0,9),Vector3(15,1,18),GOLD)
    for j in range(1,18,2):ramp.box(Z*j,Vector3(15,1.25,.33),INK)
    for sign_z in [-1,1]:
        var node:=ramp.finished(main,"Ramp",metal)
        node.position=Vector3(0,9,40*sign_z)
        node.rotation.y=PI if sign_z<0 else 0.
        leaves.append(node)

func _city():
    # Place elevated tracks at the midpoint between two existing city blocks.
    var a:=Vector3(3428,40,-3150)
    r.features["Экспресс"]=a
    _focus.append(a)
    r._block(a,Vector3(17,4,4050),STEEL)
    for side in [-3.,3.]:r._solid(a+Y*2.+X*side,Vector3(1.,1.,4050),INK)
    for j in range(-16,17):
        var base:=a+Z*124*j
        r._block(base-Y*32,Vector3(7,64,7),STEEL)
        if j%7==0:
            for side in [-1,1]:
                r._block(base+X*15*side,Vector3(16,6,148),PALE)
                r._solid(base+X*15*side+Y*17,Vector3(18,2,150),GLASS,.94)
                for k in [-60,-25,0,25,60]:r._beam(base+X*17*side+Z*k,base+X*17*side+Z*k+Y*17,1.6,INK)
    var car:=Kit.new()
    for j in range(-2,3):
        var p:=Z*25*j
        car.box(p+Y*5,Vector3(7,9,24),PALE)
        car.box(p+Y*6,Vector3(7.5,4,24.3),INK)
        car.box(p+Y*9,Vector3(7.4,2,24.5),RED)
        for k in [-11,-4,4,11]:car.box(p+Z*k+Y*6.,Vector3(7.8,5,1.1),PALE)
    main=_moving(car,"Metro",a+Y*2.5)
    var center:=Vector3(4640,10,-5100)
    _focus.append(center)
    r.features["Створки"]=center
    for i in [-1,1]:
        var axis:Vector3=center+X*i*91
        r._block(axis+X*i*360,Vector3(720,5,38),STEEL)
        for j in 7:
            var foot:Vector3=axis+X*i*j*105
            r._block(foot-Y*39,Vector3(14,75,27),STEEL)
            r._solid(foot+Y*4.,Vector3(95,.9,1),GOLD,.93)
        var deck:=Kit.new()
        deck.box(-X*i*45.5,Vector3(91,5,38),STEEL)
        for side in [-17,17]:
            for j in 5:
                var from:Vector3=Vector3(-i*j*18,3+12*(j%2),side)
                deck.beam(from,from+Vector3(-i*18,12-24*(j%2),0),2,2,RED)
            deck.box(Vector3(-i*45,15,side),Vector3(90,2,2),GOLD)
        leaves.append(_moving(deck,"Span",axis))
    secondary=_boat()
    secondary.position=center-Y*22+Z*305

func tick(dt:float,eye:Vector3):
    t+=dt
    delay-=dt
    if r.region==4 and (fmod(_ship_time,58.)!=0. or r._sun.light_energy<.42):
        _ship_time=fmod(_ship_time+dt,116.)
        if r._sun.light_energy>=.42 and (_ship_time<dt or absf(_ship_time-58.)<dt):_ship_time=0. if _ship_time<dt else 58.
    if delay>0:return
    var close:=false
    for p in _focus:
        if p.distance_squared_to(eye)<1700.*1700.:close=true
    delay=.0 if close else .14
    match r.region:
        0:
            _gondolas()
            main.rotation.y=t*.087
        1:
            var f:=fmod(t,42.)
            var fall:=smoothstep(3.,7.,f)
            var drop:=smoothstep(30.,37.,f)
            main.rotation.x=fall*1.29
            main.position=_focus[1]+Vector3(0,-fall*7.-drop*135.,58+fall*97.+f*2.)
            secondary.visible=f>5. and f<14.
            secondary.scale=Vector3.ONE*(.53+(f-5.)*.26) if secondary.visible else Vector3.ONE
            secondary.position.y=-11.-smoothstep(10.,14.,f)*13.
        2:_reflect()
        3:
            var dock:=fmod(t,1120.)
            var u:=dock if dock<560 else dock-560
            var prog:=clampf((u-13.)/534.,0.,1.)
            main.position=Vector3(3780,-12+.28*sin(.43*t),lerpf(-4836.,3796.,prog if dock<560 else 1.-prog))
            var swell:=main.get_node("Swell")
            swell.visible=u>14. and u<546.
            swell.rotation.y=PI if dock<560 else 0.
            var open:=smoothstep(2.,7.,u)*(1.-smoothstep(8.,12.,u))
            for i in 2:leaves[i].rotation.x=lerpf(-1.5,.18,open if ((dock<560.)==(i==0)) else 0.)
            secondary.scale=Vector3(1.+.14*sin(2*t),1.+.21*sin(3*t),1.+.08*cos(4*t))
            for i in 62:
                var rel:=fposmod(t*.34+i*.712,1.)
                var p:Vector3=_focus[0]+Vector3(-101.-39.*rel*rel,(1.-rel)*185.,sin(i*13.8)*26.)
                if i>=49:p=secondary.position+Vector3(cos(i*3.)*rel*57.,sin(PI*rel)*33.,sin(i*3.)*rel*58.)
                movers.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))
        4:
            var k:=fmod(t/26.,8.)
            var segment:=floori(k)
            var station:=4.-absf(segment-4)
            var next:=4.-absf(segment+1-4)
            main.position.z=-3150.+(lerpf(station,next,smoothstep(.15,.99,k-segment))-2)*868.
            # Finish the crossing if the player changes weather mid-cycle.
            var phase:=fmod(_ship_time,58.)
            var raised:=smoothstep(4.,15.,phase)*(1.-smoothstep(43.,54.,phase))
            for i in 2:leaves[i].rotation.z=raised*(1.-2.*i)*1.13
            var swell:=secondary.get_node("Swell")
            swell.visible=phase>4. and phase<54.
            swell.rotation.y=PI if _ship_time>=58. else 0.
            secondary.position.z=-5100.+305.*cos(_ship_time*PI/58.)
