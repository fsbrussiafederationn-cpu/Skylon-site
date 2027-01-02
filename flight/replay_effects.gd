extends Node3D
## The viewer never advances the live effects or damage systems. All positions
## come from the clock on the recording, including when seeking in reverse.
const Flares=preload("res://flight/cinders.gd")
const Stroke=preload("res://flight/burst_mesh.gd")
const Field=preload("res://sortie/field_record.gd")
const Body=preload("res://flight/comet.gd")
const BANK:=13
var brush:=Stroke.new()
var field:Field
var strips:MeshInstance3D
var rockets:Array[Body]=[]
var quiet:=false
var active:=0
var scrap:Array[MeshInstance3D]=[]

static func record(g,f):
    if not g.get("sortie") or not g.sortie.live:return
    var live=g.sortie.live
    var sparks=g.get("sparks")
    for slot in live.sections._pool:
        if not slot.slot or slot.tag.y<0.:continue
        var pose:Transform3D=slot.slot.transform
        f.fragments.append(slot.tag)
        f.fragments.append(pose.origin)
        f.fragments.append(pose.basis.x)
        f.fragments.append(pose.basis.y)
        f.fragments.append(pose.basis.z)
    if is_instance_valid(g.get("sector")):f.field=Field.capture(g.sector)
    if not is_instance_valid(sparks) or not sparks.get("embers"):return
    f.hot=sparks.embers.sample(f.t)
    f.remote=sparks.distant_embers.sample(f.t)
    var a=sparks.token
    var b=sparks.response
    var c=live._strips
    var life:float=live._strip_duration if is_instance_valid(c) and c.visible else 0.
    if not a.visible and not b.visible and life<=0.:return
    f.objects.resize(BANK)
    f.objects[0]=Vector3(a.paint_key+1 if a.visible else 0,b.paint_key+1 if b.visible else 0,life)
    if a.visible:_store(f.objects,1,a.transform)
    if b.visible:_store(f.objects,5,b.transform)
    if life>0.:_store(f.objects,9,c.transform)

static func _store(row:PackedVector3Array,i:int,pose:Transform3D):
    row[i]=pose.origin
    row[i+1]=pose.basis.x
    row[i+2]=pose.basis.y
    row[i+3]=pose.basis.z

static func _load(row:PackedVector3Array,i:int)->Transform3D:
    return Transform3D(Basis(row[i+1],row[i+2],row[i+3]),row[i])

static func has_effects(tape:Array)->bool:
    for f in tape:
        if not f.fragments.is_empty() or not f.field.is_empty() or not f.hot.is_empty() or not f.remote.is_empty() or not f.objects.is_empty():return true
    return false

func setup(tape:Array,region:int,reduced:bool):
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    quiet=reduced
    add_child(brush)
    for f in tape:
        if scrap.is_empty() and not f.fragments.is_empty():
            for n in preload("res://sortie/sections.gd").MAX_FALLING:
                var piece:=MeshInstance3D.new()
                piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
                add_child(piece)
                piece.hide()
                scrap.append(piece)
        if not field and not f.field.is_empty():
            field=Field.new()
            add_child(field)
            field.prepare(region)
        if f.objects.size()==BANK:
            if not strips and f.objects[0].z>0.:strips=Flares.strips(self)
            if rockets.is_empty() and (f.objects[0].x>0. or f.objects[0].y>0.):
                for i in 2:
                    var m:=Body.new()
                    add_child(m)
                    rockets.append(m)
        if field and strips and not rockets.is_empty() and not scrap.is_empty():break

func seek(tape:Array,index:int,w:float,cam:Camera3D,film):
    var a=tape[index]
    var b=tape[mini(tape.size()-1,index+1)]
    var stamp:=lerpf(a.t,b.t,w)
    brush.clear()
    active=Flares.project(a.hot,stamp,brush,cam.position,cam.basis,quiet)
    active+=Flares.project(a.remote,stamp,brush,cam.position,cam.basis,quiet)
    if field:
        field.seek_frame(a.field,b.field,w,cam.position,quiet)
        if field.visible:field.draw_fire(brush,cam.basis)
    if film and not scrap.is_empty():_debris(film,a.fragments,b.fragments,w)
    _hardware(tape,index,w,a.objects,b.objects,cam)
    brush.finish()

func _hardware(tape:Array,index:int,w:float,a:PackedVector3Array,b:PackedVector3Array,cam:Camera3D):
    var now:Vector3=a[0] if not a.is_empty() else Vector3.ZERO
    var later:Vector3=b[0] if not b.is_empty() else Vector3.ZERO
    for i in rockets.size():
        var m:=rockets[i]
        m.visible=now[i]>0.
        if not m.visible:continue
        var k:=1+i*4
        var id:=int(now[i])-1
        if id!=m.paint_key:m.select(id)
        var pose:=_load(a,k)
        if now[i]==later[i] and a[k].distance_squared_to(b[k])<62500.:
            pose=pose.interpolate_with(_load(b,k),w)
        m.transform=pose
        _trace(tape,index,pose.origin,k,i,id+1,cam)
    if not strips:return
    strips.visible=now.z>0.
    if not strips.visible:return
    var tf:=_load(a,9)
    var life:=now.z
    if later.z>0. and later.z<=now.z:
        life=lerpf(now.z,later.z,w)
        tf=tf.interpolate_with(_load(b,9),w)
    strips.transform=tf
    strips.transparency=smoothstep(1.75,3.3,3.3-life)

func _trace(tape:Array,frame:int,from:Vector3,k:int,side:int,tag:int,cam:Camera3D):
    var size:=clampf(cam.position.distance_to(from)*.001,.25,2.)
    brush.star(from,size*1.6,Color("ffd8a4"),cam.basis)
    var n:=4 if quiet else 9
    for i in mini(frame+1,n):
        var slot:PackedVector3Array=tape[frame-i].objects
        if slot.is_empty() or int(slot[0][side])!=tag:break
        var to:=slot[k]
        var d:=from.distance_squared_to(to)
        if d>62500.:break
        if d>.001:
            var right:=(from-to).cross(cam.basis.z).normalized()
            var alpha:=1.-float(i)/n
            brush.line(from,to,right*size*(.6+i*.24),Color(.89,.88,.84,.27*alpha),4.)
        from=to

func _debris(film,a:PackedVector3Array,b:PackedVector3Array,w:float):
    var mask:=0
    for j in range(0,a.size(),5):
        var tag:=a[j]
        var actor:=int(tag.y)
        if actor>=film.planes.size():continue
        var hull=film.shapes.bodies.get(film.planes[actor])
        if not hull:continue
        var section:=int(tag.z)
        var model:MeshInstance3D=hull.pieces[section]
        var slot:=int(tag.x)
        var part:=scrap[slot]
        if part.mesh!=model.mesh:
            part.mesh=model.mesh
            for k in hull.material_map[section].size():
                part.set_surface_override_material(k,hull.skin.get_active_material(hull.material_map[section][k]))
        mask|=1<<slot
        var pose:=_load(a,j+1)
        for k in range(0,b.size(),5):
            if b[k]==tag:
                pose=pose.interpolate_with(_load(b,k+1),w)
                break
        part.transform=pose
    for k in scrap.size():scrap[k].visible=bool(mask&(1<<k))
