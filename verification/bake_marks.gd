extends SceneTree
# Offline only. Sample real surface triangles, with area weighting. No runtime
# collision hulls, per-hit meshes, or access to CPU copies of the vertex data.
const Fleet=preload("res://fleet/catalog.gd")
const Airframe=preload("res://planes/aircraft.gd")
const SAMPLES:=384

func _initialize():call_deferred("run")
func bake(id:int,low:bool)->PackedVector3Array:
    var model:=Airframe.new()
    root.add_child(model)
    model.setup(id,low)
    model.ground_pose(100.,true,0.)
    var body:MeshInstance3D=model.find_child("DistantAircraft" if low else "Body",true,false)
    var vertices:=body.mesh.get_faces()
    var total:=0.
    var weights:=PackedFloat64Array()
    for i in range(0,vertices.size(),3):
        var a:=vertices[i]
        total+=(vertices[i+2]-a).cross(vertices[i+1]-a).length()
        weights.append(total)
    var samples:=PackedVector3Array()
    var rng:=RandomNumberGenerator.new()
    rng.seed=325+id
    for j in SAMPLES:
        var k:=mini(weights.size()-1,weights.bsearch((j+.5)*total/SAMPLES))*3
        var a:=vertices[k]
        var b:=vertices[k+1]
        var c:=vertices[k+2]
        var u:=sqrt(rng.randf_range(.04,.95))
        var v:=rng.randf_range(.08,.92)
        samples.append(a*(1.-u)+b*u*(1.-v)+c*v*u)
        samples.append((c-a).cross(b-a).normalized())
    model.free()
    return samples

func run():
    var points:={}
    for i in Fleet.COUNT:
        points[i]=bake(i,false)
        if i<3 or i>=11:points[i+100]=bake(i,true)
    var out:=FileAccess.open("res://planes/skin.bin",FileAccess.WRITE)
    out.store_var(points)
    out.close()
    print("[Paint atlas] ",points.size()," × ",SAMPLES)
    quit()
