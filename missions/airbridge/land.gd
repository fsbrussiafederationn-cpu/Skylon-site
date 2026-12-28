extends Node3D
## A continuous 500 km landscape. Destination and origin are different
## cities. Only the strips within the view horizon are resident.
const STEP:=10000.
const HALF:=30000.
const SECTORS:=4
const SIZE:=500000.
const Grain=preload("res://terrain/grain.png")
var region:=0
var tiles:Dictionary={}
var ground:=ShaderMaterial.new()
var roofs:=ShaderMaterial.new()
var _noise:=FastNoiseLite.new()
var _cell:=100000
var _pitch:=250.
var _built:=0

func configure(r:int,quality:int):
    region=r
    _pitch=312.5 if quality==0 else 250.
    ground.shader=preload("res://missions/airbridge/ground.gdshader")
    ground.set_shader_parameter("grain",Grain)
    ground.set_shader_parameter("rock",preload("res://terrain/alpine_rock.jpg"))
    ground.set_shader_parameter("cliff",preload("res://terrain/cliff.jpg"))
    ground.set_shader_parameter("strata",preload("res://terrain/strata.jpg"))
    ground.set_shader_parameter("region",r)
    roofs.shader=preload("res://missions/airbridge/city.gdshader")
    _noise.seed=39013+r*75
    _noise.frequency=.000092
    _noise.fractal_octaves=5
    _noise.fractal_gain=.42
    _noise.fractal_type=FastNoiseLite.FRACTAL_RIDGED

func elevation(x:float,d:float)->float:
    var river:=x-2720.-940.*sin(d*.00038)-490.*sin(d*.00073)
    var a:=absf(river)
    var width:=235.+146.*sin(d*.000206)
    var country:=smoothstep(0.,9000.,absf(x+2100.*sin(d*.000081)))
    var amplitude:float=[2900.,1980.,1390.,1960.,1380.][region]
    var ridge:=.5+.5*_noise.get_noise_2d(x,d)
    var cut:=clampf(1.-absf(_noise.get_noise_2d(x*.45+21303.,d*.32-1240.))*.45,.0,1.)
    var value:=71.+amplitude*ridge*(.47+.53*ridge)*(.16+.84*country)*(.87+.13*sin(d*.000146))*cut
    value+=310.*country*smoothstep(.28,.95,ridge)
    var outside:=smoothstep(1800.,4900.,absf(x))
    if region==3:
        value-=560.*(.77+.47*sin(d*.000113))
        width+=310.
    var city:=minf(absf(d),absf(SIZE-d))
    var blend:=maxf(smoothstep(3100.,7600.,city),outside)
    value=lerpf(58.,value,blend)
    var coast:=smoothstep(width,width+420.,a)
    return maxf(0.,lerpf(-3.,value,coast))

func height(x:float,d:float)->float:
    # Same diagonals as the visible grid. Contact never relies on the
    # sub-grid noise function, even on ridges between samples.
    var x0:=floorf(x/_pitch)*_pitch
    var d0:=floorf(d/_pitch)*_pitch
    var u:=(x-x0)/_pitch
    var v:=(d-d0)/_pitch
    var b:=elevation(x0+_pitch,d0)
    var c:=elevation(x0,d0+_pitch)
    if u+v<=1.:return (1.-u-v)*elevation(x0,d0)+u*b+v*c
    return (u+v-1.)*elevation(x0+_pitch,d0+_pitch)+(1.-v)*b+(1.-u)*c

func stream(d:float,origin:float):
    var cell:=floori(d/STEP)
    if cell==_cell:return
    _cell=cell
    for idx in tiles.keys():
        if abs(idx-cell)>SECTORS:
            tiles[idx].queue_free()
            tiles.erase(idx)
            _roofs.erase(idx)
    for i in range(cell-SECTORS,cell+SECTORS+1):
        if not tiles.has(i):tiles[i]=_build(i)
        tiles[i].position.z=origin-i*STEP

# Only the first nine terrain strips are required immediately. For the
# next one, spread sampling and slope construction across several frames.
class Samples:
    var number:int
    var line:=0
    var points:=PackedVector3Array()
    var normals:=PackedVector3Array()
    var uv:=PackedVector2Array()
    func _init(index:int):
        number=index

var _pending:Samples
var _triangles:=PackedInt32Array()
var _roofs:Dictionary={}
var prepared:=0

func _sample_row(t:Samples):
    var cols:=roundi(2.*HALF/_pitch)
    var rows:=roundi(STEP/_pitch)
    var stride:=cols+1
    var iz:=t.line
    t.line+=1
    if iz<=rows:
        var d:=t.number*STEP+_pitch*iz
        for j in cols+1:
            var x:float=j*_pitch-HALF
            t.points.append(Vector3(x,elevation(x,d),-iz*_pitch))
            t.uv.append(Vector2(x,d))
        return
    iz-=rows+1
    for j in cols+1:
        var a:=iz*stride+j
        var dy:=t.points[mini(a+1,iz*stride+cols)].y-t.points[maxi(a-1,iz*stride)].y
        var f:float=t.points[a+stride].y if iz<rows else elevation(j*_pitch-HALF,t.number*STEP+STEP+_pitch)
        var b:float=t.points[a-stride].y if iz>0 else elevation(j*_pitch-HALF,t.number*STEP-_pitch)
        t.normals.append(Vector3(-dy,2.*_pitch,f-b).normalized())

func prepare_ahead():
    if _cell>=50:return
    var next:=_cell+SECTORS+1
    if _pending==null or _pending.number!=next:_pending=Samples.new(next)
    if _pending.line<2*(roundi(STEP/_pitch)+1):_sample_row(_pending)

func _build(index:int)->Node3D:
    _built+=1
    var base:=Node3D.new()
    base.name="Kilometre_"+str(index*10)
    add_child(base)
    var item:=MeshInstance3D.new()
    var cols:=roundi(2.*HALF/_pitch)
    var rows:=roundi(STEP/_pitch)
    var stride:=cols+1
    # Every strip has identical index topology.
    if _triangles.is_empty():
        for z in rows:
            for x in cols:
                var a:=z*stride+x
                _triangles.append_array(PackedInt32Array([a,a+stride,a+1,a+1,a+stride,a+stride+1]))
    var t:=_pending if _pending!=null and _pending.number==index else Samples.new(index)
    if t==_pending:
        if t.line==2*(rows+1):prepared+=1
        _pending=null
    while t.line<2*(rows+1):_sample_row(t)
    var data:=[]
    data.resize(Mesh.ARRAY_MAX)
    data[Mesh.ARRAY_VERTEX]=t.points
    data[Mesh.ARRAY_TEX_UV]=t.uv
    data[Mesh.ARRAY_NORMAL]=t.normals
    data[Mesh.ARRAY_INDEX]=_triangles
    var m:=ArrayMesh.new()
    m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
    item.mesh=m
    item.material_override=ground
    item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    base.add_child(item)
    if index==0 or index==50:_city(base,index,0.,true)
    elif posmod(index,6)==3:_city(base,index,4200.,false)
    return base

func _city(base:Node3D,index:int,offset:float,capital:bool):
    var gen:=RandomNumberGenerator.new()
    gen.seed=1575+index*555+region
    var limit:=17 if capital else 6
    var count:=(2*limit+1)*(2*limit+1)
    var blocks:=MultiMesh.new()
    blocks.transform_format=MultiMesh.TRANSFORM_3D
    blocks.use_colors=true
    blocks.mesh=BoxMesh.new()
    blocks.instance_count=count
    var n:=0
    var hue:Color=[Color("c5cecc"),Color("92a6b0"),Color("cfad88"),Color("bdcad5"),Color("7295b9")][region]
    var center:=Vector2(-920.+gen.randf_range(-310.,430.),offset)
    var city:Dictionary={}
    _roofs[index]=[center,city]
    for i in range(-limit,limit+1):
        for j in range(-limit,limit+1):
            if gen.randf()<.12 or i%6==0 or j%5==0:continue
            var x:=center.x+i*130.
            var z:=center.y+j*146.
            var floor_y:=height(x,index*STEP+z)
            if floor_y<28.:continue
            var downtown:=1.-smoothstep(.0,limit*1.12,Vector2(i,j).length())
            var h:float=18.+gen.randf_range(24.,80.)+pow(downtown,2.4)*gen.randf_range(70.,475.)
            if not capital:h*=.39
            var dims:=Vector3(gen.randf_range(58.,108.),h+42.,gen.randf_range(46.,118.))
            blocks.set_instance_transform(n,Transform3D(Basis.from_scale(dims),Vector3(x,floor_y+h*.5-21.,-z)))
            city[Vector2i(i,j)]=Vector3(dims.x*.5,floor_y+h,dims.z*.5)
            blocks.set_instance_color(n,hue.lerp(Color("445364"),gen.randf()*.84))
            n+=1
    blocks.visible_instance_count=n
    var buildings:=MultiMeshInstance3D.new()
    buildings.multimesh=blocks
    buildings.name="Skyline"
    buildings.material_override=roofs
    buildings.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    base.add_child(buildings)

# Only the road block under the aircraft can contain a roof. Coordinates
# are in the same route grid as the visual instances and never drift.
func in_building(x:float,y:float,d:float)->bool:
    if y>1600.:return false
    var sector:=floori(d/STEP)
    for k in range(sector-1,sector+2):
        if not _roofs.has(k):continue
        var data:Array=_roofs[k]
        var offset:Vector2=Vector2(x,d-k*STEP)-data[0]
        var cell:=Vector2i(roundi(offset.x/130.),roundi(offset.y/146.))
        if not data[1].has(cell):continue
        var roof:Vector3=data[1][cell]
        if y<=roof.y and absf(offset.x-cell.x*130.)<roof.x and absf(offset.y-cell.y*146.)<roof.z:return true
    return false
