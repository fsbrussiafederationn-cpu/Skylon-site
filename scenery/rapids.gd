extends MeshInstance3D
## Alpine runoff. Water follows the exact ground triangles; fed by the snow
## shelf at the upper end of the last steep descent into the reservoir.
const STRIDE:=9
var mouth:=Vector3.ZERO
var _grade:=0.
var _stones:MultiMeshInstance3D
var _seed:=RandomNumberGenerator.new()
var _poses:Array[Transform3D]=[]
func _bed(x:float)->float:
    return -3350.+51.*sin(x*.0062)+16.*sin(x*.019)

func setup(terrain):
    _seed.seed=83711
    var st:=SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var prev:=Vector3.ZERO
    var length:=0.
    for i in 290:
        var x:float=-3290.+i*3.75
        var mid:=_bed(x)
        var here:=Vector3(x,terrain.ground_height(x,mid),mid)
        if i>0:
            length+=prev.distance_to(here)
            _grade=lerpf(_grade,smoothstep(.22,1.,(prev.y-here.y)/3.75),.26)
        prev=here
        var radius:float=(17.+sin(x*.044)*2.1+sin(x*.089)*1.3)*(1.-_grade*.39)*smoothstep(-3290.,-3259.,x)+.1
        radius+=smoothstep(-2435.,-2210.,x)*30.
        if i%3==0 and here.y> -9.:
            for d in [-1.,1.]:
                # Groups straddling the wet edge break the silhouette at
                # low altitudes. No shadow or physics bodies on these pebbles.
                var offset:=_seed.randf_range(.53,1.32)
                var z:float=mid+radius*d*offset
                var at:=Vector3(x,terrain.ground_height(x,z),z)
                var span:=_seed.randf_range(1.4,4.6)*(1.+_grade*.32)
                var rock:=Basis(Vector3.UP,_seed.randf_range(0.,TAU))
                rock=rock.scaled(Vector3(span*1.72,span,span*.77))
                _poses.append(Transform3D(rock,at))
        for j in STRIDE:
            var u:float=(j-4)*.25
            var z:float=mid+radius*u
            var bed:float=terrain.ground_height(x,z)
            st.set_uv(Vector2(u,length))
            st.set_uv2(Vector2(_grade,absf(u)))
            st.add_vertex(Vector3(x,bed+.62-.74*pow(absf(u),8.),z))
            if i>0 and j>0:
                var a:int=i*STRIDE+j
                for index in [a-STRIDE-1,a-STRIDE,a,a-STRIDE-1,a,a-1]:
                    st.add_index(index)
        mouth=here
        if here.y< -14.:break
    mesh=st.commit()
    cast_shadow=SHADOW_CASTING_SETTING_OFF
    material_override=ShaderMaterial.new()
    material_override.shader=preload("res://scenery/rapids.gdshader")
    material_override.set_shader_parameter("turbulence",preload("res://terrain/grain.png"))
    visibility_range_end=7500.
    visibility_range_end_margin=350.
    _stones=MultiMeshInstance3D.new()
    var primitive:=SphereMesh.new()
    primitive.radial_segments=6
    primitive.rings=3
    primitive.radius=1.
    primitive.height=2.
    var batch:=MultiMesh.new()
    batch.transform_format=MultiMesh.TRANSFORM_3D
    batch.mesh=primitive
    batch.instance_count=_poses.size()
    for i in _poses.size():batch.set_instance_transform(i,_poses[i])
    _poses.clear()
    _stones.multimesh=batch
    _stones.cast_shadow=SHADOW_CASTING_SETTING_OFF
    _stones.visibility_range_end=2300.
    _stones.visibility_range_end_margin=220.
    _stones.material_override=StandardMaterial3D.new()
    _stones.material_override.albedo_color=Color("4d575b")
    _stones.material_override.roughness=.81
    add_child(_stones)

func advance(clock:float,night:float,q:int):
    visible=q>0
    if not visible:return
    _stones.visible=q>=2
    material_override.set_shader_parameter("clock",clock)
    material_override.set_shader_parameter("brightness",1.-night*.8)
