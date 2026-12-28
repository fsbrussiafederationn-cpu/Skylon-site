extends RefCounted
## Low relief shelves along the grain of steep terrain. The rock uses the
## exact same material / weather as the parent tile and no physics objects.
const Maps = preload("res://maps/registry.gd")
const Lots = preload("res://systems/plateaus.gd")
const ROOT_DEPTH := .48
const MIN_ALTITUDE := [230., 89., 62., 49., 150.]
const MIN_GRADE := [.65, .71, .58, .48, .64]
const RESERVES := [
    [Rect2(2480,-900,1000,1110), Rect2(3230,-1870,3450,350), Rect2(7170,-3240,650,650)],
    [Rect2(890,-1180,1210,950), Rect2(1130,-5760,1330,1330)],
    [Rect2(-6400,-1900,1090,1090), Rect2(-8640,-2420,4650,450),
        Rect2(1150,-2280,1220,1170), Rect2(1510,1190,2190,1780)],
    [Rect2(-10420,-9380,1540,1540), Rect2(9090,-10500,2100,3370)],
    [Rect2(150,-8300,10500,10500)]
]

static func _reserved(region:int)->Array[Rect2]:
    var areas:Array[Rect2]=[]
    areas.assign(RESERVES[region])
    for p:Vector2 in [Vector2.ZERO, Maps.EXTRA[0], Maps.EXTRA[1]]:
        areas.append(Rect2(p-Vector2(640,3800), Vector2(1280,7600)))
    for p:Vector3 in Lots.LOTS[region]:
        areas.append(Rect2(Vector2(p.x,p.z)-Vector2.ONE*775., Vector2.ONE*1550.))
    for k in Maps.SITES.size():
        areas.append(Rect2(Maps.site(region,k)-Vector2.ONE*1500., Vector2.ONE*3000.))
    return areas

static func build(terrain)->void:
    var region:int=terrain.region
    if region<0 or terrain.baking or Engine.is_editor_hint():return
    var reserve:=_reserved(region)
    var rng:=RandomNumberGenerator.new()
    rng.seed=245231+region
    var forms:Array[ArrayMesh]=[]
    for k in 6:
        forms.append(_cluster(rng,region,k))
    var holder:=Node3D.new()
    holder.name="Outcrops"
    for wide in [false,true]:
        var span:float=terrain.WIDE if wide else terrain.SPAN
        var half_size:float=terrain.HALF if wide else terrain.CORE
        var tiles:Array[PackedFloat32Array]=terrain.outer if wide else terrain.patches
        var sizes:PackedInt32Array=terrain.outer_sizes if wide else terrain.strides
        for index in tiles.size():
            var n:=sizes[index]
            if n==0:continue
            var corner:=Vector2(index%terrain.COUNT,floori(index/float(terrain.COUNT)))*span-Vector2.ONE*half_size
            var area:=Rect2(corner, Vector2.ONE*span)
            var avoid:Array[Rect2]=[]
            for rect in reserve:
                if rect.intersects(area):avoid.append(rect)
            var positions:=_place(rng,region,area,avoid,tiles[index],n)
            if positions.is_empty():continue
            var mesh:=MultiMesh.new()
            mesh.mesh=forms[rng.randi()%forms.size()]
            mesh.transform_format=MultiMesh.TRANSFORM_3D
            mesh.instance_count=positions.size()
            for j in positions.size():
                mesh.set_instance_transform(j,positions[j])
            var batch:=MultiMeshInstance3D.new()
            batch.multimesh=mesh
            batch.position=Vector3(corner.x,0,corner.y)
            batch.material_override=terrain.land
            batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            batch.visibility_range_end=3650. if wide else 2700.
            batch.visibility_range_end_margin=175.
            holder.add_child(batch)
    terrain.add_child(holder,false,Node.INTERNAL_MODE_BACK)

static func _place(rng:RandomNumberGenerator,region:int,area:Rect2,avoid:Array[Rect2],
        heights:PackedFloat32Array,n:int)->Array[Transform3D]:
    var result:Array[Transform3D]=[]
    var pitch:=area.size.x/float(n-1)
    var min_y:float=MIN_ALTITUDE[region]
    var cutoff:float=MIN_GRADE[region]
    var budget:=207 if area.size.x<2000. else 90
    var radius:=clampf(pitch*.67,17.,42.)
    for j in budget:
        var u:=rng.randf_range(.7,n-1.7)
        var v:=rng.randf_range(.7,n-1.7)
        var index:=int(u)+n*int(v)
        if heights[index]<min_y-80.:continue
        # The two faces share the descending diagonal. Use exactly the
        # same barycentrics as ground_height(), including the outer ring.
        var a:=u-int(u)
        var b:=v-int(v)
        var top:=a+b>1.
        var x0:=index+n if top else index
        var z0:=index+1 if top else index
        var dx:=heights[x0+1]-heights[x0]
        var dz:=heights[z0+n]-heights[z0]
        var grade_sq:=dx*dx+dz*dz
        if grade_sq<cutoff*cutoff*pitch*pitch:continue
        var normal:=Vector3(-dx,pitch,-dz).normalized()
        # Smaller fragments on sharp folds prevent long overhanging ledges.
        var hinge:=absf(heights[index]+heights[index+n+1]-heights[index+n]-heights[index+1])
        var extent:=pitch*.18 if hinge>pitch*.39 or grade_sq>pitch*pitch*6.25 else radius
        var size:=extent*rng.randf_range(.24,1.)
        # Fit both anchor and buried tip inside the same triangle. In the
        # unit right triangle, reserve only the margins into which the tip
        # moves. This keeps placement varied even on very steep faces.
        var ratio:=size*ROOT_DEPTH/pitch*(-1. if top else 1.)
        var du:=ratio*normal.x
        var dv:=ratio*normal.z
        var room:=1.+minf(0.,du+dv)-maxf(0.,du)-maxf(0.,dv)
        a=maxf(0.,du)+(1.-a if top else a)*room
        b=maxf(0.,dv)+(1.-b if top else b)*room
        if top:
            a=1.-a
            b=1.-b
        var y:=heights[index+n+1]+dx*(a-1.)+dz*(b-1.) if top else heights[index]+dx*a+dz*b
        if y<min_y:continue
        u=int(u)+a
        v=int(v)+b
        var local:=Vector2(u,v)*pitch
        var allowed:=true
        for rect in avoid:
            if rect.has_point(area.position+local):
                allowed=false
                break
        if not allowed:continue
        var strike:=Vector3(-dz,0.,dx).normalized()
        var slope:=Basis(strike,normal,strike.cross(normal))
        slope=slope*Basis(Vector3.UP,rng.randf_range(-.94,.94))
        result.append(Transform3D(slope.scaled(Vector3.ONE*size),Vector3(local.x,y,local.y)))
    return result

# Coordinates in the slope's own frame: X along the contour, Y out of the
# hill, +Z downhill. Profiles share one ledge and split at varying depths.
static func _cluster(rng:RandomNumberGenerator,region:int,variant:int)->ArrayMesh:
    var vertices:=PackedVector3Array()
    var normals:=PackedVector3Array()
    var colors:=PackedColorArray()
    var in_desert:=region==2
    var height:=rng.randf_range(.22,.31) if in_desert else rng.randf_range(.21,.41)
    var width:=rng.randf_range(.95,1.25) if in_desert else rng.randf_range(.69,1.11)
    var depth:=rng.randf_range(.42,.81) if in_desert else rng.randf_range(.55,1.12)
    var step:=rng.randf_range(.49,.81)
    var leading:=-1. if variant%2==0 else 1.
    _slab(rng,vertices,normals,colors,Vector2(leading*width*(1.-step),-.1),Vector3(width*step,height,depth))
    _slab(rng,vertices,normals,colors,Vector2(-leading*width*step,-.13),Vector3(width*(1.32-step),height*.73,depth*.88))
    var coarse:=vertices.size()
    _slab(rng,vertices,normals,colors,Vector2(leading*.23,.37),Vector3(width*.48,height*.55,depth*.66))
    _slab(rng,vertices,normals,colors,Vector2(-leading*.31,.44),Vector3(width*.31,height*.45,depth*.49))
    var indices:=PackedInt32Array()
    for i in vertices.size():indices.append(i)
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=vertices
    arrays[Mesh.ARRAY_NORMAL]=normals
    arrays[Mesh.ARRAY_COLOR]=colors
    arrays[Mesh.ARRAY_INDEX]=indices
    var mesh:=ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{.16:indices.slice(0,coarse)})
    return mesh

static func _slab(rng:RandomNumberGenerator,vertices:PackedVector3Array,normals:PackedVector3Array,
        colors:PackedColorArray,offset:Vector2,scale:Vector3):
    var root:=Vector3(offset.x,0.,offset.y)
    var toe:=Vector3(0.,-ROOT_DEPTH,0.)
    var upper:=PackedVector3Array()
    var lean:=rng.randf_range(-.36,.36)
    for pt:Vector2 in [Vector2(-.84,-.81),Vector2(.58,-.87),Vector2(.99,-.22),
            Vector2(.77,.71),Vector2(.24,.91),Vector2(-.73,.78),Vector2(-1.,.04)]:
        var x:=pt.x+rng.randf_range(-.12,.12)
        var z:=pt.y+rng.randf_range(-.11,.11)
        var h:=.04+.21*z+lean*x+rng.randf_range(-.3,.19)
        upper.append(root+Vector3(x,h,z*.83-.07)*scale)
    var crest:=root+Vector3(lean,1.,.31)*scale
    for i in upper.size():
        var j:=(i+1)%upper.size()
        _triangle(vertices,normals,colors,upper[i],upper[j],crest,.94,.94,1.)
        _triangle(vertices,normals,colors,upper[j],upper[i],toe,.94,.94,.65)

static func _triangle(vertices:PackedVector3Array,normals:PackedVector3Array,colors:PackedColorArray,
        a:Vector3,b:Vector3,c:Vector3,occlusion_a:float,occlusion_b:float,occlusion_c:float):
    var n:=(c-a).cross(b-a).normalized()
    vertices.append_array(PackedVector3Array([a,b,c]))
    normals.append_array(PackedVector3Array([
        n.lerp(Vector3.UP,.72 if a.y<.03 else .24).normalized(),
        n.lerp(Vector3.UP,.72 if b.y<.03 else .24).normalized(),
        n.lerp(Vector3.UP,.72 if c.y<.03 else .24).normalized()]))
    colors.append_array(PackedColorArray([Color(occlusion_a,1,1),Color(occlusion_b,1,1),Color(occlusion_c,1,1)]))
