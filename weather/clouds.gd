@tool
extends MultiMeshInstance3D
## Static, deterministic weather layout. One batch of projected cloud volumes
## with wind and lighting in the vertex/fragment stages, no per-frame script.
const BANKS := [
    # Windward ridges north of the runway, and the long southern valley.
    Vector3(-2750,1300,-4000), Vector3(4100,1470,-5300),
    Vector3(-300,1660,-7750), Vector3(-3700,1340,-1850),
    Vector3(4900,1810,2320), Vector3(-4100,1530,5150),
    Vector3(1520,1350,8210), Vector3(9160,1630,7390),
    # Upper layer. Leave the departure corridor and air starts clear.
    Vector3(-6460,3500,-7970), Vector3(-3610,3270,-7350),
    Vector3(4510,3660,-10250), Vector3(9560,3800,-5820),
    Vector3(12370,3370,-3180), Vector3(-10860,3890,-2340),
    Vector3(-8210,3520,3590), Vector3(2550,3670,4130),
    Vector3(-5150,3420,10420), Vector3(5370,3360,11700),
    Vector3(12600,3650,5980), Vector3(-11450,3220,7430),
    Vector3(1600,3450,-14800), Vector3(-7140,3520,-16060),
    Vector3(640,3640,17400), Vector3(18420,3470,-2780),
    Vector3(-17930,3470,2090), Vector3(17350,3820,10150),
    # Outer banks leave clear corridors over the new cities and ruins.
    Vector3(21100,3380,-25740), Vector3(-22040,3540,26100),
    Vector3(-27000,3450,-23980), Vector3(26600,3710,25100),
    Vector3(-23600,3150,-13300), Vector3(23500,3690,11800),
    Vector3(26800,3300,-9300), Vector3(-27400,3850,950),
    Vector3(10280,3740,-28100), Vector3(-10700,3520,26200),
    Vector3(-8960,3100,-23600), Vector3(11500,3620,25400),
    Vector3(1240,3640,-21500), Vector3(-860,3550,23200)
]

func _ready():
    _centers.clear()
    _radii.clear()
    _alphas.clear()
    _phases.clear()
    var batch:=MultiMesh.new()
    batch.transform_format=MultiMesh.TRANSFORM_3D
    batch.use_custom_data=true
    var quad:=QuadMesh.new()
    quad.size=Vector2(2,2)
    batch.mesh=quad
    var rng:=RandomNumberGenerator.new()
    rng.seed=65466
    batch.instance_count=BANKS.size()*5
    for i in BANKS.size():
        var low:=i<8
        var span:=rng.randf_range(1360.,2180.)
        var width:=rng.randf_range(.33,.56)
        var height:=rng.randf_range(.08,.14) if low else rng.randf_range(.165,.25)
        for j in 5:
            var size:=Vector3(1.,height,width)*span
            var point:Vector3=BANKS[i]
            var alpha:=.57 if low else .96
            if j>0:
                var side:=1. if j%2==0 else -1.
                var offset:=side*rng.randf_range(.34,.87)
                point+=Vector3(offset*size.x,size.y*rng.randf_range(-.25,.78),size.z*rng.randf_range(-.94,.94))
                size*=Vector3(rng.randf_range(.28,.62),.56,.63)
                alpha*=.74
            var index:=i*5+j
            batch.set_instance_transform(index,Transform3D(Basis.from_scale(size),point))
            var layer:=rng.randi_range(0,3)/3.
            var phase:=rng.randf()
            batch.set_instance_custom_data(index,Color(layer,alpha,phase,float(j)/4.))
            _centers.append(point)
            _radii.append(size)
            _alphas.append(alpha)
            _phases.append(phase*TAU)
    batch.custom_aabb=AABB(Vector3(-32600.,450.,-32000.),Vector3(65200.,5000.,64000.))
    multimesh=batch
    material_override=material_override.duplicate()

## Optical ellipsoids share the exact drift and density of their projected
## counterparts. The sampler only touches subclouds of nearby banks.
var _centers:=PackedVector3Array()
var _radii:=PackedVector3Array()
var _alphas:=PackedFloat32Array()
var _phases:=PackedFloat32Array()
var _clock:=0.
var _seeded:=false
var _tier:=-1

func take_control(tier:int):
    if not _seeded:
        _seeded=true
    _tier=tier
    material_override.set_shader_parameter("layer_detail",float(tier))
    material_override.set_shader_parameter("clock",_clock)

func drift(dt:float,tier:int,weather:float,solar:Vector3):
    if not _seeded or tier!=_tier:take_control(tier)
    _clock+=dt
    material_override.set_shader_parameter("clock",_clock)
    material_override.set_shader_parameter("layer_detail",float(tier))
    material_override.set_shader_parameter("storm",weather)
    material_override.set_shader_parameter("axis_sun",solar)

func center_at(i:int)->Vector3:
    var phase:=_phases[i]
    var center:=_centers[i]
    center.x+=317.*sin(_clock*(TAU/360.)+.3*sin(phase))
    center.z+=116.*sin(_clock*(TAU/180.)+phase)
    return center

func extinction(p:Vector3)->float:
    if p.y>5100. or p.y<705.:return 0.
    var density:=0.
    for i in range(0,_centers.size(),5):
        var c:=_centers[i]
        if absf(p.x-c.x)>4700. or absf(p.y-c.y)>1650. or absf(p.z-c.z)>2700.:continue
        for j in range(i,i+mini(5,_tier+2)):
            var d:=(p-center_at(j))/_radii[j]
            var overlap:=1.-smoothstep(.20,1.31,d.length())
            density=maxf(density,overlap*(.42+.6*_alphas[j]))
    return minf(1.,density)

# Each cloud bank includes a main volume and four smaller lobes. Move the
# five as one and wrap only behind the far horizon on long-haul routes.
func shift_origin(delta:Vector3):
    for i in range(0,_centers.size(),5):
        var move:=delta
        move.z=wrapf(_centers[i].z+delta.z,-30000.,30000.)-_centers[i].z
        for j in range(i,i+5):
            _centers[j]+=move
            var t:=multimesh.get_instance_transform(j)
            t.origin=_centers[j]
            multimesh.set_instance_transform(j,t)
