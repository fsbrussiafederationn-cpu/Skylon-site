extends RefCounted
## Local mesh anchors (baked in verification/bake_marks.gd). One draw for
## all close aircraft. Hide worn marks during replay and after respawn.
const Panels=preload("res://sortie/sections.gd")
const LIMIT:=6
const MAX_DRAW:=36
const AGE:=24.
class Scuff:
    var left:=0.
    var pos:=Vector3.ZERO
    var normal:=Vector3.UP
    var hot:=false
    var seed:=0.
class Surface:
    var body:MeshInstance3D
    var points:PackedVector3Array
    var marks:Array[Scuff]=[]
    var model_id:=0
    var cursor:=0
    var aircraft:Node3D
    var life:=-1
    var timer:=0.
    func _init():
        for j in LIMIT:marks.append(Scuff.new())

var _parts:Dictionary={}
var _pool:=MultiMesh.new()
var _eye:Camera3D

func setup(parent:Node3D,g):
    var f:=FileAccess.open("res://planes/skin.bin",FileAccess.READ)
    if not f:
        push_warning("Missing skin anchors")
        return
    var atlas:Dictionary=f.get_var()
    f.close()
    _eye=g.camera
    _pool.transform_format=MultiMesh.TRANSFORM_3D
    _pool.use_custom_data=true
    _pool.mesh=QuadMesh.new()
    _pool.instance_count=MAX_DRAW
    _pool.visible_instance_count=0
    var sheet:=MultiMeshInstance3D.new()
    sheet.name="WornPaint"
    sheet.multimesh=_pool
    sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    sheet.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    sheet.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
    var ink:=ShaderMaterial.new()
    ink.shader=preload("res://systems/scuff.gdshader")
    sheet.material_override=ink
    parent.add_child(sheet)
    _bind(g.player,g.craft,atlas,g.vehicle_id())
    if not g.traffic:return
    for bot:Node3D in g.traffic.bots:
        _bind(bot,bot,atlas,100+int(bot.get_meta("vehicle_id",bot.get_meta("kind",0))))

func _bind(actor:Node3D,craft:Node3D,atlas:Dictionary,id:int):
    if not atlas.has(id):return
    var skin:=Surface.new()
    skin.body=craft.find_child("DistantAircraft" if id>=100 else "Body",true,false)
    if not skin.body:return
    skin.points=atlas[id]
    skin.model_id=id%100
    skin.aircraft=actor
    _parts[actor]=skin

func contact(actor:Node3D,where:Vector3,hot:bool)->Vector3:
    var skin:Surface=_parts.get(actor)
    if skin==null or not is_instance_valid(skin.body):return where
    var life:int=actor.get_meta("life",0)
    if life!=skin.life:
        for old in skin.marks:old.left=0.
        skin.life=life
    var m:=skin.marks[skin.cursor]
    var local:=skin.body.to_local(where)
    var nearest:=INF
    var k:=0
    var points:=skin.points
    for j in range(0,points.size(),2):
        var error:=local.distance_squared_to(points[j])
        if error<nearest:
            nearest=error
            k=j
    m.pos=points[k]
    m.normal=points[k+1]
    m.hot=hot
    m.left=AGE
    m.seed=skin.cursor*.17
    skin.timer=AGE
    skin.cursor=(skin.cursor+1)%LIMIT
    return skin.body.to_global(m.pos)

func tick(dt:float,effects):
    if _parts.is_empty():return
    var count:=0
    for actor:Node3D in _parts:
        var skin:Surface=_parts[actor]
        if skin.timer<=0.:continue
        if not actor.visible or actor.get_meta("life",0)!=skin.life or not is_instance_valid(skin.body):
            skin.timer=0.
            continue
        skin.timer-=dt
        var gone:=int(actor.get_meta("detached",0))
        var near:=actor.global_position.distance_squared_to(_eye.global_position)<310.*310.
        for m in skin.marks:
            if m.left<=0.:continue
            m.left-=dt
            if m.left<=0. or not near or count>=MAX_DRAW:continue
            if gone and gone&(1<<Panels.band(skin.model_id,m.pos)):
                m.left=0.
                continue
            var point:=skin.body.to_global(m.pos)
            var normal:Vector3=(skin.body.global_basis*m.normal).normalized()
            if normal.length_squared()<.5:continue
            var up:=Vector3.RIGHT if absf(normal.y)>.9 else Vector3.UP
            var basis:=Basis.looking_at(normal,up)
            basis=basis.scaled(Vector3.ONE*(.67 if m.hot else .46))
            _pool.set_instance_transform(count,Transform3D(basis,point+normal*.017))
            _pool.set_instance_custom_data(count,Color(m.seed,minf(1.,m.left),0.,0.))
            count+=1
            if m.hot and AGE-m.left<.68:
                var t:=(AGE-m.left)/.68
                effects._puff(point+normal*(.3+t*1.6)+Vector3.UP*t,.7+t*3.,1.+t*3.,.22*(1.-t),m.seed,.82,.75*(1.-t))
    if _pool.visible_instance_count!=count:_pool.visible_instance_count=count
