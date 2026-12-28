@tool
extends Node3D
## World axes in metres: north = -Z, east = X. The original elevation
## field is sampled at 15/30/60 m, with matched borders across LOD rings.
const CORE := 15000.0
const HALF := preload("res://maps/registry.gd").HALF
const SPAN := 1500.0
const COUNT := 20
const PATH := "res://terrain/ridge.bin"
@export var land: Material
const Registry = preload("res://maps/registry.gd")
# -1 is the unmodified survey used in the editor and terrain validation.
var region: int = -1
var outposts:=false
var streamed_route:=false
var frontier
var edited_land
var route_surface:Callable
var patches: Array[PackedFloat32Array] = []
var strides := PackedInt32Array()
var triangles := 0
var _indices := {}
var outer:Array[PackedFloat32Array]=[]
var outer_sizes:=PackedInt32Array()
var baking:=false
const WIDE:=SPAN*2.
const TILES:=20

func _ready() -> void:
    if not patches.is_empty(): return
    if not baking and land:
        land=land.duplicate()
        land.set_shader_parameter("district",Registry.card(maxi(region,0)))
    if streamed_route:return
    if region>0:
        _region_grid()
        return
    var src := FileAccess.open(PATH, FileAccess.READ)
    if src == null:
        push_error("Missing topography " + PATH)
        return
    for z in COUNT:
        for x in COUNT:
            var pace := src.get_32()
            assert(pace in [1,2,4])
            var side := int(100.0/pace)+1
            var data := src.get_buffer(side*side*4).to_float32_array()
            assert(data.size()==side*side)
            if region==0:_level_outposts(x,z,side,data)
            if outposts:preload("res://systems/plateaus.gd").prepare(region,x,z,roundi(sqrt(data.size())),data)
            if edited_land:edited_land.sculpt(x,z,roundi(sqrt(data.size())),data)
            patches.append(data)
            strides.append(side)
    assert(src.get_position() == src.get_length())
    src.close()
    if not baking:_rim()
    if not baking:print("[Valley] 400+300 terrain tiles, ",triangles," triangles, 60000 x 60000 m")

func _grid(side: int) -> PackedInt32Array:
    if _indices.has(side):return _indices[side]
    var ids := PackedInt32Array()
    for z in side-1:
        for x in side-1:
            var i := z*side+x
            ids.append(i)
            ids.append(i+1)
            ids.append(i+side)
            ids.append(i+1)
            ids.append(i+side+1)
            ids.append(i+side)
    _indices[side] = ids
    return ids

var _border_cache:Dictionary[Vector2i,Vector3]={}

func _border_slope(x:int,z:int)->Vector3:
    var key:=Vector2i(x,z)
    if _border_cache.has(key):return _border_cache[key]
    var radius:=60. if maxi(absi(x),absi(z))<=18000 else 120.
    var n:=Vector3(ground_height(x-radius,z)-ground_height(x+radius,z),
        radius*2.,ground_height(x,z-radius)-ground_height(x,z+radius)).normalized()
    _border_cache[key]=n
    return n

func _slopes(side:int,data:PackedFloat32Array,step:float,origin:Vector3)->PackedVector3Array:
    var out:=PackedVector3Array()
    out.resize(data.size())
    for z in range(1,side-1):
        for x in range(1,side-1):
            var i:=z*side+x
            out[i]=Vector3(data[i-1]-data[i+1],step*2.,data[i-side]-data[i+side]).normalized()
    # Coarse and fine meshes share the same interpolated edge normals. A
    # 3 km tile facing the inner survey connects to two 1.5 km neighbours.
    for edge in 4:
        var start:int=[0,side-1,0,side*(side-1)][edge]
        var stride:=side if edge<2 else 1
        var mid:=start+stride*(side>>1)
        var outside:=maxf(absf(origin.x+step*(mid%side)),absf(origin.z+step*int(mid/side)))>CORE
        var jump:=maxi(1,roundi((120. if outside else 60.)/step))
        assert((side-1)%jump==0)
        var last:=Vector3.UP
        for offset in range(0,side,jump):
            var idx:=start+stride*offset
            var normal:=_border_slope(roundi(origin.x+step*(idx%side)),roundi(origin.z+step*int(idx/side)))
            out[idx]=normal
            if offset>0:
                for k in range(1,jump):
                    out[idx-stride*k]=normal.lerp(last,float(k)/jump).normalized()
            last=normal
    return out

func _tile(x: int,z: int,side: int,data: PackedFloat32Array,span:=SPAN,half_width:=CORE) -> void:
    if baking:return
    var step := span / (side-1)
    var center := Vector3((x+.5)*span-half_width,0.,(z+.5)*span-half_width)
    var vertices := PackedVector3Array()
    var scaled := PackedFloat32Array()
    vertices.resize(data.size())
    scaled.resize(data.size())
    for i in data.size():
        vertices[i]=Vector3((i%side)*step-span*.5, data[i], floorf(float(i)/side)*step-span*.5)
        scaled[i] = data[i]/step
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = _slopes(side,data,step,center+vertices[0])
    arrays[Mesh.ARRAY_INDEX] = _grid(side)
    var surface := ArrayMesh.new()
    surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],_lods(side))
    var tile := MeshInstance3D.new()
    tile.name = ("Tile_" if span==SPAN else "Outer_")+"%02d_%02d" % [x,z]
    tile.position = center
    tile.mesh = surface
    tile.material_override = land
    tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(tile,false,Node.INTERNAL_MODE_BACK)
    triangles += (side-1)*(side-1)*2
    if Engine.is_editor_hint(): return
    var shape := HeightMapShape3D.new()
    shape.map_width = side
    shape.map_depth = side
    shape.map_data = scaled
    var body := StaticBody3D.new()
    body.name = "Ground"
    var hit := CollisionShape3D.new()
    hit.shape = shape
    hit.scale = Vector3.ONE*step
    body.add_child(hit)
    tile.add_child(body)

## Sample the same triangle as the visible terrain. Elevation excludes
## the lake, tarmac and buildings, which have independent surfaces.
func ground_height(x: float,z: float) -> float:
    if streamed_route:return route_surface.call(x,z) if route_surface.is_valid() else 0.
    if frontier and maxf(absf(x),absf(z))>HALF:return frontier.height(x,z)
    var extended:=maxf(absf(x),absf(z))>CORE and not outer.is_empty()
    var half_width:=HALF if extended else CORE
    var span:=WIDE if extended else SPAN
    var u := clampf((x+half_width)/span,0.,COUNT)
    var v := clampf((z+half_width)/span,0.,COUNT)
    var col := mini(int(u),COUNT-1)
    var row := mini(int(v),COUNT-1)
    var index := row*COUNT+col
    var side := outer_sizes[index] if extended else strides[index]
    var a := (u-col)*(side-1)
    var b := (v-row)*(side-1)
    var i := mini(int(a),side-2)
    var j := mini(int(b),side-2)
    a -= i
    b -= j
    var data := outer[index] if extended else patches[index]
    var p := j*side+i
    if a+b<=1.:
        return data[p]*(1.-a-b)+data[p+1]*a+data[p+side]*b
    return data[p+side+1]*(a+b-1.)+data[p+1]*(1.-b)+data[p+side]*(1.-a)

# Keep all boundary vertices at every level. Neighbours may switch at
# different times and still share their seam. Physics always stays full-size.
var _reduced := {}
func _lods(side: int) -> Dictionary:
    if _reduced.has(side):return _reduced[side]
    var lods := {}
    for stride in [2,4,5]:
        if (side-1)%stride!=0 or (stride==5 and side>51): continue
        var remap := PackedInt32Array()
        for z in side:
            for x in side:
                if x==0 or z==0 or x==side-1 or z==side-1:
                    remap.append(z*side+x)
                else:
                    var u := clampi(snappedi(x,stride),stride,side-1-stride)
                    var v := clampi(snappedi(z,stride),stride,side-1-stride)
                    remap.append(v*side+u)
        var reduced := PackedInt32Array()
        var src := _grid(side)
        for t in range(0,src.size(),3):
            var a := remap[src[t]]
            var b := remap[src[t+1]]
            var c := remap[src[t+2]]
            if a!=b and b!=c and a!=c:
                reduced.append(a)
                reduced.append(b)
                reduced.append(c)
        lods[(.92 if stride==2 else 2.45)*100.0/(side-1)] = reduced
    _reduced[side] = lods
    return lods

func _level_outposts(x:int,z:int,side:int,data:PackedFloat32Array):
    var at:=Vector2(x*SPAN-CORE,z*SPAN-CORE)
    var step:=SPAN/(side-1.)
    var changed:=false
    for field:Vector2 in Registry.EXTRA:
        if absf(at.x+750-field.x)>1610 or absf(at.y+750-field.y)>4870:continue
        changed=true
        for j in side:
            var dz:=absf(at.y+step*j-field.y)
            if dz>4110: continue
            for i in side:
                var dx:=absf(at.x+step*i-field.x)
                if dx>850:continue
                var edge:=smoothstep(292.,851.,dx)
                var approach:=smoothstep(1640.,3970.,dz)
                var factor:=maxf(edge,approach)
                data[j*side+i]*=factor
    # Match the adjoining strips on their coarsest 60 m vertices.
    if not changed or side==26:return
    var every:=int((side-1)/25)
    for edge in 4:
        var stride:=side if edge<2 else 1
        var start:int=[0,side-1,0,side*(side-1)][edge]
        for k in 25:
            var n:=start+stride*every*k
            var end:=n+stride*every
            var pt:=at+Vector2(n%side,int(n/side))*step+Vector2(.5,.5)*60.
            var changed_edge:=false
            for field:Vector2 in Registry.EXTRA:
                if absf(pt.x-field.x)<930. and absf(pt.y-field.y)<4050.:changed_edge=true
            if not changed_edge:continue
            for m in range(1,every):
                data[n+stride*m]=lerpf(data[n],data[end],float(m)/every)

func _region_grid():
    var stream:=FileAccess.open("res://terrain/zone%d.bin"%region,FileAccess.READ)
    if stream==null:
        push_error("Missing topography for region %d"%region)
        return
    # Skip the small relief card used by the scope and region picker.
    var card_bytes:=stream.get_32()
    stream.seek(4+card_bytes)
    var grid:=stream.get_buffer(501*501*2)
    if grid.size()!=501*501*2:return
    if baking:land=land.duplicate()
    land.set_shader_parameter("biomes",Registry.relief(stream))
    land.set_shader_parameter("zone",region)
    var lake:MeshInstance3D=get_node("Lake")
    var ocean:PlaneMesh=lake.mesh.duplicate()
    var water:ShaderMaterial=lake.mesh.material.duplicate()
    water.set_shader_parameter("bed",Registry.relief(stream))
    water.set_shader_parameter("zone",region)
    ocean.material=water
    ocean.size=Vector2(98000.,98000.)
    lake.mesh=ocean
    lake.position=Vector3(0,-12,0)
    for z in COUNT:
        for x in COUNT:
            var data:=PackedFloat32Array()
            data.resize(26*26)
            for j in 26:
                var row:=((z*25+j)*501+x*25)*2
                for i in 26:
                    data[j*26+i]=grid.decode_u16(row+i*2)*.0625-256.
            if outposts:preload("res://systems/plateaus.gd").prepare(region,x,z,roundi(sqrt(data.size())),data)
            if edited_land:edited_land.sculpt(x,z,roundi(sqrt(data.size())),data)
            patches.append(data)
            strides.append(26)
    if not baking:_rim()
    if not baking:print("[Region] ",Registry.NAMES[region]," tiles=400+300 tris=",triangles," 60000 x 60000 m")

# 300 new 3 km tiles around the unchanged 400 core tiles. The innermost
# band uses the original 60 m pitch. Its far edges meet a 120 m grid.
static func width_at(x:int,z:int)->int:
    var ring:=mini(mini(x,z),mini(TILES-1-x,TILES-1-z))
    return 0 if ring>=5 else 51 if ring==4 else 26

func _rim():
    var stream:=FileAccess.open("res://terrain/district%d.bin"%maxi(region,0),FileAccess.READ)
    if not stream:
        push_error("Missing district elevation data")
        return
    var bytes:=stream.get_32()
    stream.seek(4+bytes)
    var raw_size:=stream.get_32()
    var raw:=stream.get_buffer(stream.get_length()-stream.get_position()).decompress(raw_size,FileAccess.COMPRESSION_ZSTD)
    if raw.size()!=raw_size:
        push_error("Truncated district elevation data")
        return
    var offset:=0
    outer.resize(TILES*TILES)
    outer_sizes.resize(TILES*TILES)
    for z in TILES:
        for x in TILES:
            var side:=width_at(x,z)
            if not side:continue
            var data:=raw.slice(offset,offset+4*side*side).to_float32_array()
            offset+=4*side*side
            if frontier and (x in [0,19] or z in [0,19]):
                for k in data.size():
                    var at:=Vector2(x*WIDE-HALF,z*WIDE-HALF)+Vector2(k%side,k/side)*WIDE/(side-1)
                    data[k]=lerpf(data[k],frontier.edge_height,smoothstep(27100.,29900.,maxf(absf(at.x),absf(at.y))))
            outer[z*TILES+x]=data
            outer_sizes[z*TILES+x]=side
    # Both sides of the original survey boundary must be available to
    # compute the same lighting even when neighbouring tiles have different LODs.
    for i in patches.size():
        _tile(i%COUNT,i/COUNT,strides[i],patches[i])
    for i in outer.size():
        if outer_sizes[i]:_tile(i%TILES,i/TILES,outer_sizes[i],outer[i],WIDE,HALF)
    _border_cache.clear()
    if not frontier:_backdrop()
    preload("res://terrain/crags.gd").build(self)

func _backdrop():
    # Beyond the play boundary only. The first row coincides with every
    # edge sample, including the corners, for a seamless return turn.
    for side in 4:
        var vertices:=PackedVector3Array()
        var ids:=PackedInt32Array()
        for row in 7:
            for i in 501:
                var t:=row/6.
                var width:=HALF+t*t*26000.
                var p:=Vector2((i-250)/250.,-1.)
                for k in side:p=Vector2(-p.y,p.x)
                var y:=ground_height(p.x*HALF,p.y*HALF)
                var pt:=p*width
                if row>0:
                    var peak:=maxf(0.,cos(pt.x*.00059+pt.y*.00025))*585.+180.
                    y=lerpf(y,-240. if region==3 else peak*(.3 if region==2 else 1.),smoothstep(0.,.77,t))
                vertices.append(Vector3(pt.x,y,pt.y))
                if row==0 or i==0:continue
                var b:=row*501+i
                ids.append_array(PackedInt32Array([b-502,b-1,b-501,b-501,b-1,b]))
        var a:=[]
        a.resize(Mesh.ARRAY_MAX)
        a[Mesh.ARRAY_VERTEX]=vertices
        a[Mesh.ARRAY_INDEX]=ids
        var surface:=ArrayMesh.new()
        surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
        var ridge:=MeshInstance3D.new()
        ridge.name="Horizon_%d"%side
        ridge.mesh=surface
        ridge.material_override=land
        ridge.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        add_child(ridge,false,Node.INTERNAL_MODE_BACK)
