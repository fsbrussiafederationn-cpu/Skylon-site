extends Node3D
## Separate original mesh triangles (including their UVs) just once per
## shared hull. Undamaged models still render in exactly their old batches.
const Fleet=preload("res://fleet/catalog.gd")
const Stock=preload("res://flight/comet.gd")
const MAX_FALLING:=10
const CORE:=0
const OUTER:=1
const INNER:=3
const TAIL:=5
const GLASS:=6
const TOTAL:=7
class Body:
    var skin:MeshInstance3D
    var source:Node3D
    var root:Node3D
    var groups:Array[Node3D]=[]
    var pieces:Array[MeshInstance3D]=[]
    var lost:=0
    var bent:=0
    var sockets:=[[],[]]
    var hinges:Array[MeshInstance3D]=[]
    var hidden:Array[MeshInstance3D]=[]
    var material_map:Array=[]
    var id:int
    var life:=0
class Scrap:
    var slot:Node3D
    var tag:=Vector3.ZERO
    var center:=Vector3.ZERO
    var velocity:=Vector3.ZERO
    var spin:=Vector3.ZERO
    var age:=0.
    var arm:=Vector3.ZERO
    var extras:Array[MeshInstance3D]=[]
    var used:=0
    func reset():
        if slot:slot.hide()
        slot=null
        for n in used:extras[n].hide()
        used=0
    func include(geo:Mesh,mat:Material,local:Transform3D):
        if used>=extras.size():return
        var piece:=extras[used]
        used+=1
        piece.mesh=geo
        piece.material_override=mat
        piece.transform=local
        piece.show()
var game
var bodies:Dictionary={}
var _cache:Dictionary={}
var _pool:Array[Scrap]=[]
var _next:=0
var active:=0

func setup(context):
    name="SeparateSurfaces"
    game=context
    for i in MAX_FALLING:
        var s:=Scrap.new()
        _pool.append(s)
        for k in 9:
            var piece:=MeshInstance3D.new()
            piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            piece.hide()
            add_child(piece)
            s.extras.append(piece)
    bind(game.player,game.craft)
    if game.traffic:
        for actor:Node3D in game.traffic.bots:bind(actor,actor.get_child(0))

static func band(id:int,p:Vector3)->int:
    var length:float=Fleet.LENGTH[id]
    if p.z>length*(.286 if id in [11,12] else .307):return TAIL
    var width:float=Fleet.SPAN[id]*.5
    if Fleet.rotor(id):width=2.75
    var side:=int(p.x>0.)
    var x:=absf(p.x)
    if x>width*.713:return OUTER+side
    if x>width*(.32 if not Fleet.rotor(id) else .62):return INNER+side
    if Fleet.jet(id) and x<1.17 and p.z<-.078*length and p.z>-.35*length:
        var upper:float=[3.45,3.01,2.95,2.92,2.89,2.52][Fleet.JETS.find(id)]
        if p.y>upper:return GLASS
    return CORE

# Retain the index order, UV seams and split normals, but keep only the
# vertices referenced by this panel. In particular, do not upload the same
# 30K vertices once per wing, tail and canopy on mobile.
static func _compact(data:Array,faces:PackedInt32Array,count:int)->Array:
    var map:=PackedInt32Array()
    var ids:=PackedInt32Array()
    map.resize(count)
    map.fill(-1)
    for k in faces.size():
        var src:=faces[k]
        if map[src]==-1:
            map[src]=ids.size()
            ids.append(src)
        faces[k]=map[src]
    var out:=[]
    out.resize(Mesh.ARRAY_MAX)
    out[Mesh.ARRAY_INDEX]=faces
    for channel in Mesh.ARRAY_INDEX:
        if data[channel]==null:continue
        var old=data[channel]
        if old.is_empty():continue
        var stride:=int(old.size()/count)
        var subset=old.slice(0,0)
        subset.resize(ids.size()*stride)
        if stride==1:
            for j in ids.size():subset[j]=old[ids[j]]
        else:
            for j in ids.size():
                var first:=ids[j]*stride
                for c in stride:subset[j*stride+c]=old[first+c]
        out[channel]=subset
    return out

func _slice(mesh:Mesh,id:int)->Array:
    var key:=mesh.get_instance_id()
    if _cache.has(key):return _cache[key]
    var cuts:Array[ArrayMesh]=[]
    var materials:=[]
    for k in TOTAL:
        cuts.append(ArrayMesh.new())
        materials.append([])
    for surface in mesh.get_surface_count():
        var data:=mesh.surface_get_arrays(surface)
        var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
        var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
        if indices.is_empty():
            indices.resize(points.size())
            for j in points.size():indices[j]=j
        var lists:Array[PackedInt32Array]=[]
        for n in TOTAL:lists.append(PackedInt32Array())
        for n in range(0,indices.size()-2,3):
            var a:=indices[n]
            var b:=indices[n+1]
            var c:=indices[n+2]
            var index:=band(id,(points[a]+points[b]+points[c])/3.)
            var target:=lists[index]
            target.append(a)
            target.append(b)
            target.append(c)
        # Reuse the authored vertex channels. Never recalculate normals or
        # merge smooth/flat edges and never change the imported resource.
        for n in TOTAL:
            if lists[n].is_empty():continue
            var buffer:=_compact(data,lists[n],points.size())
            var chunk:=cuts[n]
            chunk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,buffer)
            var k:=chunk.get_surface_count()-1
            if k>=0:
                chunk.surface_set_material(k,mesh.surface_get_material(surface))
                materials[n].append(surface)
    var entry:=[cuts,materials]
    _cache[key]=entry
    return entry

func bind(actor:Node3D,model):
    var skin:=model.find_child("Body",true,false) as MeshInstance3D
    if not skin:skin=model.find_child("DistantAircraft",true,false) as MeshInstance3D
    if not skin or not skin.mesh:return
    var record:=Body.new()
    record.source=model
    record.skin=skin
    record.life=actor.get_meta("life",0)
    record.id=model.model_id
    for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
        if part==skin or part.name in ["Exhaust","Gear","GearDoors","Pilot","Wheels","Propeller"]:continue
        if not part.mesh:continue
        if String(part.name).begins_with("Wheel") or String(part.name).begins_with("Leg"):continue
        record.hinges.append(part)
    var entry:=_slice(skin.mesh,record.id)
    record.material_map=entry[1]
    var group:=Node3D.new()
    group.name="Panels"
    group.hide()
    skin.get_parent().add_child(group)
    group.transform=skin.transform
    record.root=group
    for n in TOTAL:
        var part:=MeshInstance3D.new()
        var geo:ArrayMesh=entry[0][n]
        if geo.get_surface_count()>0:part.mesh=geo
        part.cast_shadow=skin.cast_shadow
        group.add_child(part)
        record.groups.append(part)
        record.pieces.append(part)
    bodies[actor]=record
    if record.id!=13 and not Fleet.rotor(record.id):
        # The original control animation still writes to the same local
        # transforms. An outer parent carries permanent spar distortion.
        for hinge in record.hinges:
            var id:=_hinge_zone(record,hinge)
            if id not in [OUTER,OUTER+1]:continue
            var socket:=Node3D.new()
            hinge.get_parent().add_child(socket)
            hinge.reparent(socket,false)
            record.sockets[id-OUTER].append(socket)

func _reveal(b:Body):
    b.root.show()
    b.skin.hide()
    for j in TOTAL:
        var item:=b.pieces[j]
        for k in b.material_map[j].size():
            item.set_surface_override_material(k,b.skin.get_active_material(b.material_map[j][k]))

func _hinge_zone(b:Body,item:MeshInstance3D)->int:
    var at:=b.skin.to_local(item.to_global(item.get_aabb().get_center()))
    var title:=String(item.name)
    if title.begins_with("Elevator") or title.begins_with("Rudder"):return TAIL
    if title in ["Starboard","Port"]:return (INNER if b.id==13 else OUTER)+int(title=="Starboard")
    if title.begins_with("Slat"):return OUTER+int(title.ends_with("R"))
    if title.begins_with("Flap"):return INNER+int(title.ends_with("R"))
    if title.begins_with("Aileron"):return OUTER+int(title.ends_with("R"))
    return band(b.id,at)

func bend(actor:Node3D,mask:int)->int:
    var b:Body=bodies.get(actor)
    if not b or mask==b.bent:return 0
    var prior:=b.bent
    b.bent=mask
    actor.set_meta("bent",mask)
    if mask and not b.root.visible:_reveal(b)
    if not mask and not b.lost:
        b.root.hide()
        b.skin.show()
    var rack=b.source.get("wing")
    for side in 2:
        var bit:=1<<side
        if (mask&bit)==(prior&bit):continue
        var item:=b.groups[OUTER+side]
        var hand:=1. if side else -1.
        var pivot:=Vector3(hand*Fleet.SPAN[b.id]*.343,2.4,.0)
        var r:=Basis(Vector3.BACK,hand*.1047 if mask&bit else 0.)
        var local:=Transform3D(r,pivot-r*pivot)
        if item.get_parent()==b.root:item.transform=local
        var shift:=b.skin.global_transform*local*b.skin.global_transform.affine_inverse()
        for socket:Node3D in b.sockets[side]:
            var ref:Transform3D=socket.get_parent().global_transform
            socket.transform=ref.affine_inverse()*shift*ref if mask&bit else Transform3D.IDENTITY
        if rack:
            var ref:Transform3D=rack.global_transform
            rack.fold(side,ref.affine_inverse()*shift*ref if mask&bit else Transform3D.IDENTITY)
    return mask & ~prior

func detach(actor:Node3D,section:int,velocity:Vector3)->bool:
    var b:Body=bodies.get(actor)
    if not b or section<=0 or section>=TOTAL or b.lost&(1<<section):return false
    if b.lost==0:_reveal(b)
    var part:=b.groups[section]
    var at:=b.skin.global_transform*part.transform
    var s:=_pool[_next]
    _next=(_next+1)%MAX_FALLING
    _remove(s)
    s.slot=part
    # Plane 0 is the local player. The viewer uses slots 1..20 for the AI.
    var channel:=0
    if game and actor!=game.player:
        channel=game.traffic.bots.find(actor)+1 if game.traffic else -1
        if channel==0:channel=-1
    s.tag=Vector3((_next+MAX_FALLING-1)%MAX_FALLING,channel,section)
    s.age=0.
    b.lost|=1<<section
    actor.set_meta("detached",b.lost)
    part.reparent(self,false)
    part.global_transform=at
    part.reset_physics_interpolation()
    var sign_x:=1. if section%2==0 else -1.
    var side:float=sign_x*Fleet.SPAN[b.id]*(.41 if section<INNER else .245)
    if Fleet.rotor(b.id):side*=.35
    s.arm=Vector3(side,2.,0.) if section<TAIL else Vector3(0.,2.8,Fleet.LENGTH[b.id]*(.39 if section==TAIL else -.2))
    s.center=at*s.arm
    s.velocity=velocity+at.basis*(Vector3(sign_x*4.,1.,3.) if section!=GLASS else Vector3(0.,17.,5.))
    s.spin=Vector3(.51,sign_x*.28,sign_x*.82).normalized()
    for item in b.hinges:
        if not item.visible or _hinge_zone(b,item)!=section:continue
        s.include(item.mesh,item.material_override,at.affine_inverse()*item.global_transform)
        b.hidden.append(item)
        item.hide()
    var rack=b.source.get("wing")
    if section<TAIL and rack:
        var side_id:=(section-1)%2
        for n in rack.count:
            var anchor:Vector3=rack.slots[n]
            if int(anchor.x>0.)!=side_id:continue
            if section<INNER and absf(anchor.x)<Fleet.SPAN[b.id]*.333:continue
            var id:int=rack.key_at(n)
            s.include(Stock.shape(id),Stock.enamel(id),Transform3D(Basis.from_scale(Vector3.ONE*rack.SCALE),anchor))
        rack.separate(side_id,section<INNER,Fleet.SPAN[b.id]*.333)
    for k in s.used:
        var item:=s.extras[k]
        item.reparent(part,false)
        item.reset_physics_interpolation()
    return true

func restore(actor:Node3D):
    var b:Body=bodies.get(actor)
    if not b:return
    b.life=actor.get_meta("life",0)
    if b.bent:bend(actor,0)
    if b.lost==0:return
    b.root.hide()
    b.skin.show()
    for part in b.groups:
        if part.get_parent()==b.root:continue
        for s in _pool:
            if s.slot==part:_remove(s)
        part.reparent(b.root,false)
        part.transform=Transform3D.IDENTITY
        part.show()
    for hinge in b.hidden:hinge.show()
    b.hidden.clear()
    b.lost=0
    actor.set_meta("detached",0)
    if b.source.get("wing"):b.source.wing.repair()

func _remove(s:Scrap):
    for k in s.used:
        var obj:=s.extras[k]
        if obj.get_parent()!=self:obj.reparent(self,false)
    s.reset()

func tick(dt:float):
    active=0
    for s in _pool:
        if not s.slot:continue
        s.age+=dt
        s.velocity*=exp(-dt*.27)
        s.velocity.y-=9.81*dt
        s.center+=s.velocity*dt
        var spin:Basis=(s.slot.basis*Basis(s.spin,dt*(3.25+1.6*exp(-s.age)))).orthonormalized()
        s.slot.transform=Transform3D(spin,s.center-spin*s.arm)
        active+=1
        if s.age>19. or s.center.y<=game._ground(s.center)+.17:_remove(s)


# Only for a replay model. Parts never leave their parent, seeking backwards
# simply reveals the correct surfaces. No physics or debris are created.
func display(actor:Node3D,mask:int):
    var b:Body=bodies.get(actor)
    if not b or b.lost==mask:return
    if mask==0 and not b.bent:
        b.root.hide()
        b.skin.show()
    else:
        _reveal(b)
        for k in TOTAL:b.pieces[k].visible=not (mask&(1<<k))
    for h in b.hinges:
        var side:=_hinge_zone(b,h)
        if side!=CORE:h.visible=not (mask&(1<<side))
    b.lost=mask
