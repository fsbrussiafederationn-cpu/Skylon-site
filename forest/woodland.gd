extends RefCounted
## Deterministic local groves across the complete 60 km maps. Recycle a
## constant-size pool, dispatch at most one patch per frame during flight.
const GRID:=1440.
const EDGE:=3
const Registry=preload("res://maps/registry.gd")
const Relief=preload("res://terrain/crags.gd")
const DENSITY:=[26,10,8,27,24]
const MAX_ALT:=[1710.,160.,80.,830.,1110.]
const LOW:=[-8.,3.,-9.,-7.,-4.]
const MAX_GRADE:=[.73,.45,.36,.78,.70]
const SCALE:=[1.,.57,.79,.93,.95]
var terrain
var zone:int
var blocked:Array[Rect2]=[]
var jobs:Array[Vector2i]=[]
var spare:Array[MultiMeshInstance3D]=[]
var loaded:Dictionary[Vector2i,MultiMeshInstance3D]={}
var models:Array[ArrayMesh]=[]
var last:=Vector2i(999,999)
var next_lod:=Vector3.INF
var radius:=-1

func setup(parent:Node3D,land,region:int,spruces:Array[ArrayMesh],color:Material):
    terrain=land
    zone=region
    if zone<=1:
        models=spruces
    else:
        models=[_leaf(color,0),_leaf(color,1),_leaf(color,2)]
    blocked=Relief._reserved(region)
    if region==4:
        blocked.append(Rect2(1200,-8540,9940,11700))
        blocked.append(Rect2(9140,4180,3790,4100))
    blocked.append(Rect2(592,-5900,182,11800)) # rail and highway
    if zone==0:
        blocked.append(Rect2(-1150,-1770,595,220))
    for j in (2*EDGE+1)*(2*EDGE+1):
        var tile:=MultiMeshInstance3D.new()
        tile.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
        var batch:=MultiMesh.new()
        batch.transform_format=MultiMesh.TRANSFORM_3D
        batch.mesh=models[2]
        tile.multimesh=batch
        tile.visible=false
        tile.visibility_range_end=8200.
        tile.visibility_range_end_margin=180.
        tile.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        parent.add_child(tile,false,Node.INTERNAL_MODE_BACK)
        spare.append(tile)

func _schedule(center:Vector2i,r:int):
    last=center
    radius=r
    jobs.clear()
    for id:Vector2i in loaded.keys():
        var d:Vector2i=(center-id).abs()
        if maxi(d.x,d.y)>r:
            var old:=loaded[id]
            loaded.erase(id)
            old.visible=false
            spare.append(old)
    for z in range(center.y-r,center.y+r+1):
        for x in range(center.x-r,center.x+r+1):
            var id:=Vector2i(x,z)
            if not loaded.has(id) and abs(x)<=21 and abs(z)<=21:
                jobs.append(id)
    jobs.sort_custom(func(a:Vector2i,b:Vector2i):return a.distance_squared_to(center)>b.distance_squared_to(center))

func _lod(tile:MultiMeshInstance3D,eye:Vector3):
    var distance:=eye.distance_to(tile.position)
    var level:=0 if distance<1120. else 1 if distance<2320. else 2
    if tile.visibility_range_end<=2800:level=maxi(level,1)
    if tile.multimesh.mesh!=models[level]:tile.multimesh.mesh=models[level]

func advance(eye:Vector3):
    if not is_instance_valid(terrain):return
    var center:=Vector2i(roundi(eye.x/GRID),roundi(eye.z/GRID))
    var sample:MultiMeshInstance3D=spare.back() if spare.size() else loaded[last]
    var reach:=2 if sample.visibility_range_end<3400 else EDGE
    if last!=center or radius!=reach:_schedule(center,reach)
    if not jobs.is_empty() and not spare.is_empty():
        var id:Vector2i=jobs.pop_back()
        var tile:MultiMeshInstance3D=spare.pop_back()
        loaded[id]=tile
        _fill(id,tile)
        _lod(tile,eye)
    if next_lod.distance_squared_to(eye)<12100.:return
    next_lod=eye
    for tile in loaded.values():_lod(tile,eye)

func _fill(id:Vector2i,tile:MultiMeshInstance3D):
    var origin:=Vector2(id)*GRID
    var half:=Vector2.ONE*GRID*.5
    var bounds:=Rect2(origin-half,half*2.)
    var local:Array[Rect2]=[]
    for area in blocked:
        if area.encloses(bounds):
            tile.multimesh.instance_count=0
            return
        if area.intersects(bounds):local.append(area)
    var rng:=RandomNumberGenerator.new()
    rng.seed=hash(Vector3i(id.x,id.y,zone+749))
    var points:Array[Transform3D]=[]
    var avg:=0.
    for cluster in DENSITY[zone]:
        var base:=origin+Vector2(rng.randf(),rng.randf())*GRID-half
        var canopy:=rng.randf_range(.66,1.31)*float(SCALE[zone])
        var spread:=Vector2(rng.randf_range(70.,170.),rng.randf_range(83.,245.))
        var drift:=rng.randf_range(-.65,.65)
        # Scatter by elliptical stands, with bands of scrub at lower altitude.
        for j in rng.randi_range(38,88):
            var offset:=Vector2(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.))
            if offset.length_squared()>1.:continue
            var point:=base+Vector2(offset.x+offset.y*drift,offset.y)*spread
            if not bounds.has_point(point):continue
            if absf(point.x)>29985. or absf(point.y)>29985.:continue
            var exclude:=false
            for site in local:
                if site.has_point(point):
                    exclude=true
                    break
            if exclude:continue
            var x:=point.x
            var z:=point.y
            if zone==0 and x< -1750. and x> -5600. and absf(z+3350.-51.*sin(x*.0062)-16.*sin(x*.019))<60.:continue
            var y:float=terrain.ground_height(x,z)
            if y<float(LOW[zone]) or y>float(MAX_ALT[zone]):continue
            if zone==2 and y>24. and not (absf(z+5480.)<1380. and absf(x-4680.)<2020.):continue
            var delta:=Vector2(terrain.ground_height(x+8.,z)-y,terrain.ground_height(x,z+8.)-y)
            if delta.length_squared()>pow(8.*float(MAX_GRADE[zone]),2.):continue
            var size:=canopy*rng.randf_range(.65,1.15)
            var basis:=Basis(Vector3.UP,rng.randf_range(0.,TAU))
            var shape:=Vector3(size,size*rng.randf_range(.74,1.23),size)
            points.append(Transform3D(basis.scaled(shape),Vector3(x-origin.x,y-.32,z-origin.y)))
            avg+=y
    var batch:=tile.multimesh
    batch.instance_count=points.size()
    if points.is_empty():return
    avg/=points.size()
    tile.position=Vector3(origin.x,avg,origin.y)
    for i in points.size():
        var t:=points[i]
        t.origin.y-=avg
        batch.set_instance_transform(i,t)
    tile.visible=true

func _leaf(material:Material,level:int)->ArrayMesh:
    # Compact hardwood and palm silhouettes. Share the canopy at distance.
    var tree=preload("res://cockpit/shell.gd").new()
    var height:=15.
    var sun:=Color("648444") if zone!=2 else Color("8c9651")
    var shade:=Color("26482b") if zone!=2 else Color("696f31")
    var palm:=zone in [2,3]
    var center:=Vector3.UP*height
    if level<2:
        tree.tube(Vector3.DOWN*2,center,.69,.41,Color("674325"),4,false)
    var count:=8 if level==0 else 6 if level==1 else 4
    for i in count:
        var angle:=float(i)*TAU/count
        var ray:=Vector3.RIGHT.rotated(Vector3.UP,angle)
        var side:=ray.cross(Vector3.UP)
        var tint:=sun.lerp(shade,float((i+2)%3)*.37)
        if level==0 and palm:
            var elbow:=center+ray*3.4+Vector3.UP*(2+i%4)
            var end:=center+ray*(7+i%3)-Vector3.UP*(i%3+1)
            tree.quad(center,elbow-side*1.35,end,elbow+side*1.35,tint)
        else:
            var v1:=center+ray*6.8
            var v2:=center+ray.rotated(Vector3.UP,TAU/count)*6.8
            var base:=Vector3.DOWN if level==2 else center-Vector3.UP*6.
            tree.cap(center+Vector3.UP*5.,v1,v2,(ray+Vector3.UP).normalized(),tint)
            tree.cap(base,v2,v1,ray,shade)
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=tree.v
    arrays[Mesh.ARRAY_NORMAL]=tree.n
    arrays[Mesh.ARRAY_COLOR]=tree.c
    arrays[Mesh.ARRAY_INDEX]=tree.ix
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    mesh.surface_set_material(0,material)
    return mesh
