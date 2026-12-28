extends Node3D
## Independent visual meshes. Local up is Y, the nose points toward -Z.
## The two front tyres share an axle, while the rear follows its own radius.
const SCENES:=[preload("res://fleet/rotors/ah.scn"),preload("res://fleet/rotors/mi.scn")]
const FINISH=preload("res://fleet/rotors/finish.gdshader")
var _shell:Node3D
var _lift:Node3D
var _tail:Node3D
var _wheels:Node3D
var _caster:Node3D
var _finish:ShaderMaterial
var _large:=false
var _rotation:=0.
var _spin:=0.
const Tyres=preload("res://planes/tyres.gd")
var _main_angle:=0.
var _caster_angle:=0.
var _wash:StandardMaterial3D
var _arc:MeshInstance3D
var _sweep:MeshInstance3D

func setup(id:int)->void:
    assert(id==3 or id==4)
    if is_instance_valid(_shell):_shell.free()
    _large=id==4
    _shell=SCENES[int(_large)].instantiate()
    add_child(_shell)
    if not _large:
        _finish=ShaderMaterial.new()
        _finish.shader=FINISH
        _finish.set_shader_parameter("blue",_large)
        for part:MeshInstance3D in _shell.get_children():
            part.material_override=_finish
    _lift=_shell.get_node("Main")
    _tail=_shell.get_node("Tail")
    _wheels=_shell.get_node("Wheels")
    _caster=_shell.get_node("Caster")
    _rotation=0.
    _spin=0.
    _main_angle=0.
    _caster_angle=0.
    _wash=StandardMaterial3D.new()
    _wash.vertex_color_use_as_albedo=true
    _wash.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    _wash.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _wash.cull_mode=BaseMaterial3D.CULL_DISABLED
    _arc=_swept(_lift,false)
    _sweep=_swept(_tail,true)
    animate(0.,false,0.)

func roll_wheels(distance:float,dt:=0.):
    _main_angle=fmod(_main_angle-Tyres.angle(distance,.353 if _large else .34,dt),TAU)
    _caster_angle=fmod(_caster_angle-Tyres.angle(distance,.239 if _large else .2,dt),TAU)
    _wheels.rotation.x=_main_angle
    _caster.rotation.x=_caster_angle

func animate(dt:float,running:bool,power:float)->void:
    if not is_instance_valid(_shell):return
    var intensity:=clampf(power,0.,1.)
    var speed:=lerpf(9.8,16.5,intensity) if running else 0.
    _spin=move_toward(_spin,speed,dt*(12. if running else 5.))
    _rotation=fposmod(_rotation+_spin*dt,TAU*4.)
    _lift.rotation.y=-_rotation if _large else _rotation
    _tail.rotation.x=_rotation*3.25
    var blur:=smoothstep(2.,16.,_spin)
    _arc.visible=blur>.015
    _sweep.visible=_arc.visible
    if _arc.visible:_wash.albedo_color=Color(1.,1.,1.,blur)

# Soft short shutter trails follow the blade geometry, never a full opaque disc.
func _swept(rotor:Node3D,tail:bool)->MeshInstance3D:
    var positions:=PackedVector3Array()
    var colors:=PackedColorArray()
    var ids:=PackedInt32Array()
    var phases:Array
    var radius:float
    if tail:
        phases=[-.045,.59,PI-.045,PI+.59] if _large else [-2.538,-.443,.608,2.700]
        radius=1.93 if _large else 1.408
    else:
        phases=[-2.148,-.892,.365,1.622,2.878] if _large else [-2.333,-.76,.807,2.38]
        radius=8.63 if _large else 7.33
    var arc:float=-.83 if tail else (-.396 if _large else .405)
    for start:float in phases:
        for i in 8:
            var u:=i/7.
            var angle:=start+arc*u
            for j in 6:
                var t:float=[.095,.24,.63,.94,.978,1.][j]
                var radial:=radius*t
                var a:=cos(angle)*radial
                var b:=sin(angle)*radial
                var sag:=-(.366 if _large else .24)*t*t
                var p:=Vector3(0.,a,b) if tail else Vector3(a,sag,b)
                var c:=Color("242831")
                if j>=4:c=Color("bd4941") if _large else Color("e6ad54")
                c.a=.25*pow(1.-u,2.)*smoothstep(.09,.24,t)
                if j==5:c.a=0.
                positions.append(p)
                colors.append(c)
                if i>0 and j>0:
                    var v:=positions.size()-1
                    ids.append_array(PackedInt32Array([v-7,v-1,v,v,v-6,v-7]))
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=positions
    arrays[Mesh.ARRAY_COLOR]=colors
    arrays[Mesh.ARRAY_INDEX]=ids
    var batch:=MeshInstance3D.new()
    batch.name="BladeMotion"
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    batch.mesh=mesh
    batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    batch.material_override=_wash
    rotor.add_child(batch)
    return batch
