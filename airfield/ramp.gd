extends Node3D
## Static apron, four shared airframe batches plus a single tyre batch.
## No collision nodes, scripts or physics ticks per parked aircraft.
const Rules=preload("res://systems/match_rules.gd")
const Kit=preload("res://cockpit/shell.gd")
const MODELS:=[preload("res://planes/0bot.res"),preload("res://planes/1bot.res"),
    preload("res://planes/11bot.res"),preload("res://planes/12bot.res")]
const TINT:=[Color("d4e5ff"),Color("80929e"),Color("eee3cb"),Color("98a396"),Color("fffefd")]
const Y=Vector3.UP
const X=Vector3.RIGHT
var destructible:=Rules.PARKED_DESTRUCTIBLE
var places:=PackedVector3Array()
var boxes:Array[AABB]=[]
var alive:=PackedByteArray()
var _batches:Array[MultiMesh]=[]
var _empty:=Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO)

func _batch(mesh:Mesh,id:String,count:int,end:float)->MultiMesh:
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.use_colors=true
    mm.mesh=mesh
    mm.instance_count=count
    var inst:=MultiMeshInstance3D.new()
    inst.name=id
    inst.multimesh=mm
    inst.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    inst.visibility_range_end=end
    inst.visibility_range_end_margin=100.
    add_child(inst)
    _batches.append(mm)
    return mm

func _gear()->Mesh:
    var k:=Kit.new()
    var mat:=StandardMaterial3D.new()
    mat.vertex_color_is_srgb=true
    mat.vertex_color_use_as_albedo=true
    mat.roughness=.82
    for p:Vector3 in [Vector3(0,.35,-3.68),Vector3(-1.55,.47,2.1),Vector3(1.55,.47,2.1)]:
        k.tube(p,p+Y*1.94,.114,.095,Color("abb3bc"),5)
        k.tube(p-X*.18,p+X*.18,p.y,p.y,Color("202329"),10)
        k.tube(p-X*.192,p+X*.192,p.y*.46,p.y*.46,Color("858b91"),8)
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=k.v
    arrays[Mesh.ARRAY_NORMAL]=k.n
    arrays[Mesh.ARRAY_COLOR]=k.c
    arrays[Mesh.ARRAY_INDEX]=k.ix
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,mat)
    return mesh

func layout():
    name="FlightLine"
    # Camera left of the taxiway. Preserve the marked routes, the rotor pads
    # and access to the three playable stands.
    for i in 4:
        for j in 3:places.append(Vector3(-320.,.12,-1259.+i*114.+j*25.))
    for i in 5:
        for j in 2:places.append(Vector3(290.,.12,-1221.+i*110.+j*28.))
    for i in 6:places.append(Vector3(-269.,.12,-711.5+i*133.))
    places.resize(mini(Rules.MAX_PARKED,places.size()))
    alive.resize(places.size())
    alive.fill(1)
    for i in MODELS.size():
        _batch(MODELS[i],"Row%d"%i,(places.size()+3-i)>>2,2900.)
    var feet:=_batch(_gear(),"Tyres",places.size(),1900.)
    var contact_plane:=PlaneMesh.new()
    contact_plane.size=Vector2(20.,26.)
    var shade:=ShaderMaterial.new()
    shade.shader=preload("res://airfield/footprint.gdshader")
    contact_plane.material=shade
    var shadows:=_batch(contact_plane,"Contacts",places.size(),1750.)
    for i in places.size():
        var pos:=places[i]
        var axis:=Basis(Y,PI*.5 if pos.x>0. or pos.x< -300. else -PI*.5)
        var tr:=Transform3D(axis,pos)
        var jet:=_batches[i%4]
        jet.set_instance_transform(i>>2,tr)
        jet.set_instance_color(i>>2,TINT[(i*3+i/4)%TINT.size()])
        feet.set_instance_transform(i,tr)
        feet.set_instance_color(i,Color.WHITE)
        shadows.set_instance_transform(i,Transform3D(axis,pos+Y*.05))
        shadows.set_instance_color(i,Color.WHITE)
        boxes.append(AABB(pos-Vector3(10.,0.,6.4),Vector3(20.,4.4,12.8)))

func contact(a:Vector3,b:Vector3)->int:
    if minf(a.y,b.y)>5. or minf(a.z,b.z)>0. or maxf(a.z,b.z)<-1320. or minf(a.x,b.x)>330. or maxf(a.x,b.x)<-345.:return -1
    if maxf(absf(a.x),absf(b.x))<250.:return -1
    for i in boxes.size():
        if alive[i] and (boxes[i].has_point(b) or boxes[i].intersects_segment(a,b)!=null):return i
    return -1

func remove_at(i:int)->bool:
    if not destructible or i<0 or i>=alive.size() or not alive[i]:return false
    alive[i]=0
    _batches[i%4].set_instance_transform(i>>2,_empty)
    _batches[4].set_instance_transform(i,_empty)
    _batches[5].set_instance_transform(i,_empty)
    return true
