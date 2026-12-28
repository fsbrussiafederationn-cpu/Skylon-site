extends RefCounted
## Expansion apron footprints are shared by rendering and ground handling.
const DECKS := [
    Rect2(-186,-1408,42,2816),
    Rect2(-445,-1346,259,1386),
    Rect2(155,-1346,294,658),
    Rect2(449,-1346,129,2500),
    Rect2(155,963,294,190),
    Rect2(420.5,592,28.5,84),
    Rect2(420.5,-278,28.5,48),
    Rect2(-144,-1398,111.5,36),
    Rect2(-144,-958,111.5,36),
    Rect2(-144,-248,111.5,36),
    Rect2(-144,622,111.5,36),
    Rect2(-144,1362,111.5,36)
]
static func on_tarmac(p:Vector3)->bool:
    if p.x< -445. or p.x>578. or absf(p.z)>1408.:return false
    var here:=Vector2(p.x,p.z)
    for rect:Rect2 in DECKS:
        if rect.has_point(here):return true
    return false

const Kit=preload("res://cockpit/shell.gd")
const X=Vector3.RIGHT
const Y=Vector3.UP
const Z=Vector3.BACK
const WHITE=Color("eee9dd")
const PANEL=Color("aeb8bf")
const NIGHT=Color("192531")
const STEEL=Color("3d5267")
const OCEAN=Color("2d6c80")
const GLASS=Color("476579")
const RED=Color("ce4930")
const SUN=Color("efae39")
const LAMP=Color("ffe3a2")
const COOL=Color("8ab9fd")
const TEAL=Color("59ffe0")
const EAST=Vector3(520,.12,820)

var reg
var block=Kit.new()
var detail=Kit.new()
var lights=Kit.new()
var paint:=StandardMaterial3D.new()
var source:=StandardMaterial3D.new()
var parent:Node3D

func _finish(id:String):
    for pair in [[block,10500.,true],[detail,2400.,false],[lights,5100.,false]]:
        var k=pair[0]
        if k.v.is_empty():continue
        var item=k.finished(parent,id+("Shell" if k==block else "Lights" if k==lights else "Details"),source if k==lights else paint)
        item.visibility_range_end=pair[1]
        item.visibility_range_end_margin=140.
        if pair[2]:item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    block=Kit.new()
    detail=Kit.new()
    lights=Kit.new()

func _deck():
    var slabs=Kit.new()
    for footprint:Rect2 in DECKS:
        var a:=Vector3(footprint.position.x,.12,footprint.position.y)
        var w:=X*footprint.size.x
        var d:=Z*footprint.size.y
        var tint:=Color("72787c") if footprint.size.x>100 and footprint.size.y>80 else Color("4b5155")
        slabs.quad(a,a+d,a+w+d,a+w,tint)
        if footprint.size.x<130. and footprint.size.y>400.:
            for j in range(0,int(footprint.size.y),28):
                for sign_x in [1.,footprint.size.x-1.]:
                    lights.box(a+X*sign_x+Z*j+Y*.24,Vector3(.58,.42,.58),COOL)
    var mat:=ShaderMaterial.new()
    mat.shader=preload("res://airfield/district.gdshader")
    mat.set_shader_parameter("gravel",preload("res://airfield/aggregate.png"))
    slabs.finished(parent,"NewAprons",mat)
    for i in 4:
        var center:=EAST+Z*i*70.
        for j in 18:
            var offset:=X.rotated(Y,j*TAU/18.)*25.4
            lights.box(center+offset+Y*.11,Vector3(.64,.24,.64),TEAL)
    _finish("Apron")

func _solid(p:Vector3,d:Vector3,c:Color):
    block.box(p,d,c)
    reg._register(p,d)

func _tower(p:Vector3):
    block.tube(p,p+Y*6,20,16,STEEL,12)
    block.tube(p+Y*5,p+Y*62,10,7,PANEL,12)
    block.tube(p+Y*55,p+Y*64,7,18,STEEL,12)
    block.tube(p+Y*64,p+Y*68,18,18,OCEAN,12)
    block.tube(p+Y*68,p+Y*76,15,20,GLASS,12)
    block.tube(p+Y*76,p+Y*77,21,21,WHITE,12)
    block.tube(p+Y*77,p+Y*79,21,17,RED,12)
    block.tube(p+Y*79,p+Y*83,9,7,PANEL,12)
    for i in 12:
        var v:=Z.rotated(Y,TAU*i/12.)
        detail.beam(p+v*15+Y*68,p+v*20+Y*76,.6,.7,NIGHT)
        detail.beam(p+v*10+Y*6,p+v*7+Y*55,.52,.62,STEEL)
        if i%2==0:
            lights.box(p+v*19+Y*79.2,Vector3(.85,.8,.85),RED)
    for j in [-1,0,1]:
        var tip:Vector3=p+X*5*j+Y*(99-abs(j)*7)
        block.tube(p+X*5*j+Y*81,tip,.45,.24,NIGHT,5)
        lights.box(tip,Vector3(.8,1,.8),RED)
    for h in [9,40,44,48]:
        block.tube(p+Y*h,p+Y*(h+1.7),10.5-h*.048,10.45-h*.048,OCEAN,12)
    reg._register(p+Y*30,Vector3(19,60,19))
    reg._register(p+Y*70,Vector3(36,21,36))
    reg._register(p+Y*89,Vector3(1,19,1))

func _shed(p:Vector3,accent:Color):
    _solid(p+Y*11,Vector3(86,22,80),PANEL)
    block.box(p-X*43+Y*10,Vector3(1.2,20,69),STEEL)
    block.box(p-X*43+Y*21,Vector3(2.,2.,82),accent)
    for s in [-1,1]:
        block.box(p+Z*40.1*s+Y*14,Vector3(87,3.8,.7),accent)
        block.box(p+Z*40.1*s+Y*9,Vector3(87,4,.7),GLASS)
        for j in range(-39,40,8):
            detail.box(p+Z*40.6*s+Y*11+X*j,Vector3(.65,22,.55),WHITE)
        for j in range(1,33,5):
            detail.box(p-X*43.7+Z*j*s+Y*10,Vector3(.8,20,.17),NIGHT)
        lights.box(p+Z*39*s+Y*22.9-X*41,Vector3(.9,.7,.9),RED)
        for j in range(-28,29,14):
            detail.box(p+X*j+Z*11*s+Y*22.38,Vector3(9,.65,9),STEEL)
            detail.box(p+X*j+Z*11*s+Y*22.76,Vector3(8,.32,8),GLASS)
    for j in range(2,20,2):detail.box(p-X*43.68+Y*j,Vector3(.18,.15,68),PANEL)
    for j in range(-35,36,10):
        lights.box(p-X*44.1+Y*19.7+Z*j,Vector3(.35,.34,4.4),LAMP)
        detail.box(p+Y*22.2+Z*j,Vector3(87,.35,.32),WHITE)
    for j in [-1,0,1]:
        block.box(p+Z*j*3+X*43.1+Y*14,Vector3(.35,13,1.7),accent,Basis(X,.4))

func _terminal():
    var main:=Vector3(-384,0,-380)
    _solid(main+Y*9,Vector3(71,18,727),STEEL)
    for side in [-1,1]:
        block.box(main+X*35.6*side+Y*11,Vector3(.9,10,725),GLASS)
        for j in range(-356,360,12):
            detail.box(main+X*36.2*side+Y*11+Z*j,Vector3(.8,10,.7),NIGHT)
        for h in [6,12,16]:
            block.box(main+X*36*side+Y*h,Vector3(2,.52,723),WHITE)
    for wing in 12:
        var center:=main+Z*(wing-5.5)*61.
        var slope:=.145 if wing%2 else -.145
        block.box(center+Y*23,Vector3(89,1.6,62),PANEL,Basis(X,slope))
        for side in [-1,1]:
            detail.box(center+X*34*side+Y*23.9,Vector3(7,.5,59),GLASS,Basis(X,slope))
            detail.box(center+X*42*side+Y*22,Vector3(.6,2.,61),OCEAN,Basis(X,slope))
            detail.beam(center+X*36*side+Y*6,center+X*41*side+Y*22,1.,1.,PANEL)
            lights.box(center+X*42*side+Y*21,Vector3(.5,.4,13),LAMP)
    reg._register(main+Y*22,Vector3(87,6,728))
    for i in 6:
        var gate:=Vector3(-331,0,-711.5+i*133.)
        _solid(gate+Y*7,Vector3(36,6,8),OCEAN)
        block.box(gate+Y*7,Vector3(36,2,8.2),GLASS)
        block.box(gate+Y*10,Vector3(37,.5,9),PANEL)
        _solid(gate+X*18+Y*5.5,Vector3(8,11,14),SUN)
        detail.box(gate+X*22+Y*6,Vector3(.6,6,13),NIGHT)
        for k in range(-14,15,4):
            detail.box(gate+X*k+Y*7,Vector3(.35,5.,8.5),WHITE)
        for side in [-1,1]:
            var van:Vector3=gate+X*26+Z*38*side
            detail.box(van+Y,Vector3(10,2,3.4),WHITE)
            detail.box(van+Y*2.35,Vector3(9,1,3.3),GLASS)
            detail.box(van+Y*2.92,Vector3(10,.25,3.5),SUN)
            detail.box(van+Y*1.1,Vector3(10.2,.35,3.5),SUN)
    _finish("Terminal")

# Headquarters over the west concourse. The wordmark and flag are part of
# the airport mesh, so the sign can be read from either the road or the sky.
func _headquarters():
    var p:=Vector3(-383,0,-380)
    var steel:=Color("2a3641")
    var windows:=Color("325569")
    _solid(p+Y*43.,Vector3(76.,40.,133.),steel)
    _solid(p+Y*71.,Vector3(62.,18.,105.),STEEL)
    for i in 12:
        var upper:=i>=8
        var width:=62. if upper else 76.
        var span:=105. if upper else 133.
        var h:=28.+i*4.48
        var c:=p+Y*h
        block.box(c,Vector3(width+.9,3.8,span+1.),windows.lightened(.025*(i%4)))
        block.box(c-Y*2.,Vector3(width+1.6,.47,span+1.6),PANEL if i in [0,7,8,11] else steel)
        for side in [-1,1]:
            for n in range(-10,11):
                var pane:Vector3=c+X*(width*.5+.51)*side+Z*(span*.046)*n
                detail.box(pane,Vector3(.32,3.9,.45),steel)
                if (n*13+i*5+side)%9==0:lights.box(pane+Z*2.35,Vector3(.16,2.4,3.4),Color("b1a380"))
    block.box(p+Y*80,Vector3(65.,1.4,108.),PANEL)
    block.box(p+Y*81.,Vector3(53.,1.3,96.),steel)
    for k in 6:
        var ac:=p+Z*(k-2.5)*13.+Y*84.
        block.box(ac,Vector3(17,5.,9.),PANEL)
        detail.box(ac+Y*2.56,Vector3(16,.22,6.),STEEL)
    for side in [-1,1]:
        var mast:Vector3=p+Vector3(-14.,81.,42.*side)
        block.tube(mast,mast+Y*14.,.62,.31,PANEL,6)
        lights.box(mast+Y*14.,Vector3(.94,1.05,.94),RED)
        block.box(p+X*39.+Y*44.+Z*62.*side,Vector3(4.,38.,3.7),PANEL)
    reg._register(p+Y*83.,Vector3(19,8,82))
    var board:=p+X*41.+Y*48.
    _solid(board,Vector3(3.,21.,110.),NIGHT)
    for side in [-1,1]:
        block.box(board+Y*10.45*side,Vector3(3.4,.45,110.5),WHITE)
        lights.box(board+X*1.72+Y*9.5*side,Vector3(.28,.18,108.),COOL)
    var right:=-Z
    var letters:=[
        [[0,0],[0,12],[6,12],[8,10],[8,7.6],[6,6],[0,6],[3.3,6],[8,0]],
        [[0,12],[0,2],[2,0],[6,0],[8,2],[8,12]],
        [[8,12],[2,12],[0,10],[0,8],[2,6],[6,6],[8,4],[8,2],[6,0],[0,0]],
        [[8,12],[2,12],[0,10],[0,8],[2,6],[6,6],[8,4],[8,2],[6,0],[0,0]],
        [[1,12],[7,12],[4,12],[4,0],[1,0],[7,0]],
        [[0,0],[3.9,12],[4.4,12],[8,0],[6.68,4.2],[1.35,4.2]]]
    for i in letters.size():
        var start:=board+X*2.35-Y*6.+right*(-49.+i*12.4)
        var a:=Vector3.ZERO
        for pt in letters[i]:
            var b:Vector3=start+right*pt[0]+Y*pt[1]
            if a!=Vector3.ZERO:lights.beam(a,b,1.42,1.42,Color("f7f6ec"))
            lights.box(b,Vector3(1.43,1.43,1.43),Color("f7f6ec"))
            a=b
    var flag:=board+X*2.05+right*37.
    for j in 3:lights.box(flag+Y*(1-j)*4.4,Vector3(.64,4.4,23.5),[Color.WHITE,Color("154aa4"),Color("e32b38")][j])
    _finish("Headquarters")

func _cargo():
    var colors:=[RED,STEEL,OCEAN,SUN,PANEL]
    var rng:=RandomNumberGenerator.new()
    rng.seed=144
    for yard in range(4):
        var base:=Vector3(535,0,-770+yard*347)
        _solid(base+Y*7,Vector3(68,14,144),PANEL)
        block.box(base+Y*14,Vector3(71,.75,147),STEEL)
        block.box(base+Y*12-X*34,Vector3(1.2,2,144),colors[yard])
        for k in range(-61,62,11):
            block.box(base-X*34+Z*k+Y*4,Vector3(.8,8,7),NIGHT)
            detail.box(base-X*34.5+Z*k+Y*9,Vector3(.31,1,8),SUN)
            lights.box(base-X*34.6+Z*k+Y*9.5,Vector3(.4,.6,2.1),LAMP)
            detail.box(base+Z*k+Y*14.5,Vector3(52,.4,2),PANEL)
        for row in 5:
            var center:=base+Z*(103+row*24)
            for column in 10:
                var stack:=rng.randi_range(1,4)
                var spot:=center+X*(column-4.5)*6.7
                for level in stack:
                    var p:=spot+Y*(level*3.1+1.62)
                    block.box(p,Vector3(5.4,3.,15.),colors[rng.randi()%5])
                    detail.box(p+Z*7.5,Vector3(.25,3,.27),PANEL)
                reg._register(spot+Y*(stack*1.55),Vector3(5.4,stack*3.1,15.))
    _finish("Cargo")

func _line():
    var parking=preload("res://airfield/ramp.gd").new()
    parent.add_child(parking)
    reg.ramp=parking
    parking.layout()
    for pos:Vector3 in parking.places:
        var sign_x:=1. if pos.x< -300. or pos.x>0. else -1.
        var p:=pos+Y*.026
        detail.box(p,Vector3(30.,.024,.24),SUN)
        detail.box(p-X*4.*sign_x,Vector3(.32,.026,3.8),SUN)
        for side in [-1,1]:
            detail.box(p+Z*side*9.5,Vector3(29.,.02,.16),WHITE)
            detail.box(p+Z*side*8.1+X*14.45*sign_x,Vector3(.18,.02,3.),WHITE)
            var chock:Vector3=p+Z*1.55*side+X*.96*sign_x
            detail.box(chock+Y*.10,Vector3(.26,.19,.64),SUN)
    for x in [-382.,222.]:
        detail.box(Vector3(x,.154,-1054.),Vector3(.28,.025,537.),SUN)
        for j in 18:
            for side in [-1,1]:
                lights.box(Vector3(x+19*side,.22,-1313.+j*30.),Vector3(.43,.2,.43),COOL)

func _lamps():
    for x in [-327,430,567]:
        for z in range(-1190,1140,166):
            if x<0 and (z< -765 or z> -35):continue
            if x==430 and (z> -700 and z<900):continue
            if x==567 and z<602:continue
            var p:=Vector3(x,0,z)
            block.tube(p,p+Y*22,.52,.28,STEEL,5)
            block.box(p+Y*22,Vector3(.7,1.5,6.8),NIGHT)
            for k in [-2,0,2]:
                lights.box(p+Y*22+Z*k-X*.1,Vector3(.8,1.,1.4),LAMP)
            reg._register(p+Y*11,Vector3(1,22,1))
    _finish("Lamps")

func _gate(p:Vector3):
    for side in [-1,1]:
        var at:Vector3=p+Z*28.*side
        at.y=reg._ground.ground_height(at.x,at.z)
        _solid(at+Y*1.94,Vector3(1.35,4.,1.35),STEEL)
        for i in 4:
            detail.box(at+Y*(.63+i*.8),Vector3(1.39,.33,1.39),SUN)
        lights.box(at+Y*4.06,Vector3(.95,.35,.95),RED)
    var booth:Vector3=p-X*signf(p.x)*6.+Z*34.
    booth.y=reg._ground.ground_height(booth.x,booth.z)
    _solid(booth+Y*2.,Vector3(6.,4.,8.),STEEL)
    block.box(booth+Y*2.7,Vector3(6.14,1.6,8.12),GLASS)
    block.box(booth+Y*4.1,Vector3(7.5,.4,9.3),PANEL)
    block.box(booth+Y*3.77,Vector3(6.3,.3,8.3),SUN)
    lights.box(booth+Y*3.55-Z*4.12,Vector3(4.,.22,.3),LAMP)

func _fence():
    # Keep both runway approach lanes open. Each panel follows its own
    # terrain sample. Group short segments into one proxy for the map grid.
    var spans:Array[Transform3D]=[]
    var steel:=Color("435464")
    var edges:=[
        [Vector2(-478.,-1595.),Vector2(-478.,-1110.)],
        [Vector2(-478.,-1054.),Vector2(-478.,1605.)],
        [Vector2(586.,-1595.),Vector2(586.,608.)],
        [Vector2(586.,664.),Vector2(586.,1605.)]]
    for z in [-1595.,1605.]:
        edges.append([Vector2(-478.,z),Vector2(-89.,z)])
        edges.append([Vector2(89.,z),Vector2(586.,z)])
    for endpoints in edges:
        var a:Vector2=endpoints[0]
        var b:Vector2=endpoints[1]
        var total:=ceili(a.distance_to(b)/9.)
        var before:=Vector3.ZERO
        var start:=Vector3.ZERO
        for j in total+1:
            var plane:=a.lerp(b,float(j)/total)
            var p:=Vector3(plane.x,reg._ground.ground_height(plane.x,plane.y)-.24,plane.y)
            if j>0:
                var axis:=p-before
                var normal:=axis.cross(Y).normalized()
                spans.append(Transform3D(Basis(axis,Y*2.56,normal),(p+before)*.5+Y*1.65))
                if j%4==0 or j==total:
                    reg._register((start+p)*.5+Y*1.48,(start-p).abs()+Vector3(.2,2.96,.2),false)
                    start=p
            else:start=p
            if j%8==0:lights.box(p+Y*3.12,Vector3(.32,.23,.32),RED)
            before=p
    var kit:=Kit.new()
    kit.box(Vector3(-.495,-.04,0.),Vector3(.021,1.16,.19),steel)
    kit.box(Vector3(0.,-.48,0.),Vector3(1.,.24,.39),Color("8e918c"))
    kit.box(Vector3(0.,.49,0.),Vector3(1.,.054,.16),steel)
    var proto:=kit.finished(parent,"Span",null)
    var grids:=QuadMesh.new()
    grids.size=Vector2.ONE
    var mesh_material:=ShaderMaterial.new()
    mesh_material.shader=preload("res://airfield/fence.gdshader")
    for pass_id in 2:
        var mm:=MultiMesh.new()
        mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.instance_count=spans.size()
        mm.mesh=proto.mesh if pass_id==0 else grids
        for i in spans.size():mm.set_instance_transform(i,spans[i])
        var item:=MultiMeshInstance3D.new()
        item.name="Fence" if pass_id==0 else "Wire"
        item.multimesh=mm
        item.material_override=paint if pass_id==0 else mesh_material
        item.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        item.visibility_range_end=3350. if pass_id==0 else 2410.
        item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        parent.add_child(item)
    proto.free()
    _gate(Vector3(-478.,0,-1082.))
    _gate(Vector3(586.,0,636.))
    _finish("Gates")

func build(services:Node3D,region_map):
    reg=region_map
    parent=Node3D.new()
    parent.name="Logistics"
    services.add_child(parent)
    paint.vertex_color_use_as_albedo=true
    paint.vertex_color_is_srgb=true
    paint.roughness=.65
    source.vertex_color_use_as_albedo=true
    source.vertex_color_is_srgb=true
    source.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _deck()
    for i in 5:_shed(Vector3(388,0,-1207+i*110),[OCEAN,RED,STEEL,OCEAN,SUN][i])
    for i in 4:_shed(Vector3(-239,0,-1234.+i*114.),[STEEL,OCEAN,RED,STEEL][i])
    _line()
    _finish("Repair")
    _terminal()
    _headquarters()
    _tower(Vector3(389,0,1086))
    _finish("Dispatch")
    _cargo()
    _lamps()
    _fence()

