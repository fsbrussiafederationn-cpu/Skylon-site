extends Node3D
## 300 km theatre. The existing detailed 60 km scenery remains at its centre.
## Outside it a fixed grid of 64 reusable tile nodes follows the pilot.
const HALF:=150000.
const CELL:=15000.
const STEP:=375.
const N:=40
const CORE:=30000.
const TILES:=8
const AXES:=[Vector2i(0,-1),Vector2i(-1,0),Vector2i(1,0),Vector2i(0,1),
    Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(1,1),
    Vector2i(-1,-2),Vector2i(0,-2),Vector2i(1,-2),Vector2i(-2,-1),
    Vector2i(2,-1),Vector2i(-2,0),Vector2i(2,0),Vector2i(-2,1),
    Vector2i(2,1),Vector2i(-1,2),Vector2i(0,2),Vector2i(1,2)]
var sites:=PackedVector3Array()
var anchors:Dictionary={}
var tiles:Dictionary={}
var spare:Array[MeshInstance3D]=[]
var jobs:Array[Vector2i]=[]
var _cell:=Vector2i(20000,20000)
var _region:=0
var _terrain
var _noise:=FastNoiseLite.new()
var _indices:=PackedInt32Array()
var _vertices:=PackedVector3Array()
var _normals:=PackedVector3Array()
var _samples:=PackedFloat32Array()
var _slot:Vector2i
var _row:=-1
var _preview:Texture2D
var edge_height:=60.
var generated:=0

func configure(terrain,region:int):
    _terrain=terrain
    _region=region
    _noise.seed=31884+region*53
    _noise.frequency=.000079
    _noise.fractal_octaves=4
    _noise.fractal_gain=.43
    _noise.fractal_type=FastNoiseLite.FRACTAL_RIDGED
    edge_height=-24. if region==3 else 60.
    var rng:=RandomNumberGenerator.new()
    rng.seed=160001+region
    for ij:Vector2i in AXES:
        var p:=Vector3(ij.x*60000.+rng.randi_range(-9,9)*STEP,0.,ij.y*60000.+rng.randi_range(-9,9)*STEP)
        p.y=maxf(28.,_natural(p.x,p.z)*.41)
        sites.append(p)
        anchors[ij]=p
    for j in N:
        for i in N:
            var a:=j*(N+1)+i
            for k in [a,a+1,a+N+1,a+1,a+N+2,a+N+1]:_indices.append(k)
    _samples.resize((N+3)*(N+3))
    _vertices.resize((N+1)*(N+1))
    _normals.resize(_vertices.size())

func build():
    for i in TILES*TILES:
        var node:=MeshInstance3D.new()
        node.mesh=ArrayMesh.new()
        node.material_override=_terrain.land
        node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        node.visibility_range_end=56800.
        node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        node.hide()
        add_child(node)
        spare.append(node)
    if _region==3:
        var lake:MeshInstance3D=_terrain.get_node("Lake")
        lake.mesh.size=Vector2(420000.,420000.)
    stream(Vector3.ZERO,true)

func _natural(x:float,z:float)->float:
    var n:=.5+.5*_noise.get_noise_2d(x,z)
    var basin:=.48+.38*sin(x*.000153+z*.000075)+.14*cos(z*.00037)
    var h:=float([2910.,2100.,1050.,1520.,1690.][_region])*basin*n*(.26+.74*n)
    return 40.+maxf(0.,h) if _region!=3 else maxf(-46.,h-235.)

func sample(x:float,z:float)->float:
    var border:=maxf(absf(x),absf(z))-CORE
    if border<=0.:return edge_height
    var key:=Vector2i(roundi(x/60000.),roundi(z/60000.))
    var h:=_natural(x,z)
    if anchors.has(key):
        var a:Vector3=anchors[key]
        var d:=maxf(absf(x-a.x),absf(z-a.z))
        if d<6800.:h=lerpf(a.y,h,smoothstep(770.,6100.,d))
    return lerpf(edge_height,h,smoothstep(0.,3550.,border))

func height(x:float,z:float)->float:
    var a:=floorf(x/STEP)*STEP
    var b:=floorf(z/STEP)*STEP
    var u:=(x-a)/STEP
    var v:=(z-b)/STEP
    var r:=sample(a+STEP,b)
    var s:=sample(a,b+STEP)
    if u+v<=1.:return (1.-u-v)*sample(a,b)+u*r+v*s
    return (u+v-1.)*sample(a+STEP,b+STEP)+(1.-v)*r+(1.-u)*s

func _inside(k:Vector2i)->bool:
    return k.x>=-2 and k.x<2 and k.y>=-2 and k.y<2

func stream(p:Vector3,immediate:=false):
    var cell:=Vector2i(roundi(p.x/CELL),roundi(p.z/CELL))
    if cell!=_cell:
        var jump:=maxi(absi(cell.x-_cell.x),absi(cell.y-_cell.y))>1
        immediate=immediate or jump
        _cell=cell
        var area:=Rect2i(cell-Vector2i(4,4),Vector2i(8,8))
        for k:Vector2i in tiles.keys():
            if area.has_point(k):continue
            tiles[k].hide()
            spare.append(tiles[k])
            tiles.erase(k)
        jobs.clear()
        _row=-1
        for y in range(area.position.y,area.end.y):
            for x in range(area.position.x,area.end.x):
                var k:=Vector2i(x,y)
                if _inside(k) or tiles.has(k):continue
                jobs.append(k)
    if jobs.is_empty() and _row<0:return
    var budget:=100000 if immediate else 6
    while budget>0:
        if _row<0:
            if jobs.is_empty():return
            _slot=jobs.pop_back()
            _row=0
        if _row<N+3:
            var z:=_slot.y*CELL+(_row-1)*STEP
            for i in N+3:
                _samples[_row*(N+3)+i]=sample(_slot.x*CELL+(i-1)*STEP,z)
        elif _row<2*N+4:
            var row:=_row-N-3
            for i in N+1:
                var n:=(row+1)*(N+3)+i+1
                var normal:=Vector3(_samples[n-1]-_samples[n+1],2.*STEP,_samples[n-N-3]-_samples[n+N+3])
                _vertices[row*(N+1)+i]=Vector3(i*STEP,_samples[n],row*STEP)
                _normals[row*(N+1)+i]=normal.normalized()
        else:
            var tile:MeshInstance3D=spare.pop_back()
            var a:=[]
            a.resize(Mesh.ARRAY_MAX)
            a[Mesh.ARRAY_VERTEX]=_vertices
            a[Mesh.ARRAY_NORMAL]=_normals
            a[Mesh.ARRAY_INDEX]=_indices
            tile.mesh.clear_surfaces()
            tile.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
            tile.position=Vector3(_slot.x*CELL,0.,_slot.y*CELL)
            tile.show()
            tiles[_slot]=tile
            generated+=1
            _row=-1
            if not immediate:return
            continue
        _row+=1
        budget-=1

func chart_texture()->Texture2D:
    if _preview:return _preview
    var im:=Image.create(192,192,false,Image.FORMAT_RGB8)
    for z in 192:
        for x in 192:
            var at:=(Vector2(x,z)+Vector2(.5,.5)-Vector2(96,96))*(HALF/96.)
            var h:float=_terrain.ground_height(at.x,at.y)
            var c:=Color("0e2534") if h< -11. else Color("203c42").lerp(Color("8e998a"),clampf(h/2250.,0.,1.))
            im.set_pixel(x,z,c)
    _preview=ImageTexture.create_from_image(im)
    return _preview
