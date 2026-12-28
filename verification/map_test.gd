extends SceneTree
# godot --headless --script res://verification/map_test.gd
var errors := 0
var checks := 0

func check(ok: bool, label: String) -> void:
    checks+=1
    if not ok:
        errors+=1
        if errors<8:push_error(label)

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene := preload("res://survey.tscn").instantiate()
    root.add_child(scene)
    await physics_frame
    await physics_frame
    var g = scene.get_node("Map/Terrain")
    var world: PhysicsDirectSpaceState3D = g.get_world_3d().direct_space_state
    check(g.patches.size()==400,"missing tiles")
    var seams := 0
    var biggest := 0.
    for i in 400:
        var n: int = g.strides[i]
        for offset in [1,20]:
            if (offset==1 and i%20==19) or i+offset>=400: continue
            var m: int = g.strides[i+offset]
            var steps := maxi(n,m)-1
            var worst := 0.
            for j in steps+1:
                var a := float(j)*(n-1)/steps
                var b := float(j)*(m-1)/steps
                var av := 0.
                var bv := 0.
                for k in 2:
                    var u := mini(int(a)+k,n-1)
                    var v := mini(int(b)+k,m-1)
                    av += g.patches[i][u*n+n-1 if offset==1 else (n-1)*n+u]*(1.-absf(u-a) if a<n-1 or k==0 else 0.)
                    bv += g.patches[i+offset][v*m if offset==1 else v]*(1.-absf(v-b) if b<m-1 or k==0 else 0.)
                worst=maxf(worst,absf(av-bv))
            check(worst<.001,"gap at "+str(i))
            seams+=1
            biggest=maxf(worst,biggest)
    print("Seams ",seams," max_gap_m=",biggest)
    var max_terrain_error := 0.
    for i in 400:
        var x := -15000. + float(i%20)*1500. + 677.9
        var z := -15000. + floori(i/20.)*1500. + 809.3
        var hit := world.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,6000,z),Vector3(x,-400,z)))
        var err := absf(hit.position.y-g.ground_height(x,z)) if hit.has("position") else 10000.
        max_terrain_error=maxf(max_terrain_error,err)
        check(err<.05,"physics mismatch "+str(i)+" delta "+str(err))
    print("Physics samples 400 max_error_m=",max_terrain_error)
    for x in [-25,0,25]:
        for z in range(-1499,1500,2):
            var hit := world.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,2,z),Vector3(x,-1,z)))
            check(hit.has("position") and absf(hit.position.y-.12)<.002,"runway support")
    var grove = load("res://forest/grove.res")
    var count := 0
    for i in grove.centers.size():
        var m: PackedFloat32Array = grove.transforms[i]
        for k in range(0,m.size(),12):
            var pos: Vector3 = grove.centers[i]+Vector3(m[k+3],m[k+7],m[k+11])
            var clear := not (pos.x>-130 and pos.x<490 and absf(pos.z)<1780) and not(absf(pos.x)<110 and absf(pos.z)<2050)
            var err := absf(g.ground_height(pos.x,pos.z)-pos.y-.25)
            check(clear and err<.065 and pos.y>-11,"undesired tree "+str(pos))
            count+=1
    print("Trees ",count)
    var cam = scene.get_node("Camera")
    for slot in 5:
        cam.preset(slot)
        check(cam.position.y>g.ground_height(cam.position.x,cam.position.z)+1,"preset")
    cam.preset(0)
    var controls = scene.get_node("Overlay/Controls")
    var finger := InputEventScreenTouch.new()
    finger.index=1
    finger.position=Vector2(90,550)
    finger.pressed=true
    controls._input(finger)
    var drag := InputEventScreenDrag.new()
    drag.index=1
    drag.position=Vector2(90,475)
    controls._input(drag)
    cam._process(.05)
    check(cam.position.z<1800,"touch movement")
    finger.pressed=false
    controls._input(finger)
    check(cam.joystick==Vector2.ZERO,"touch release")
    for corner in [Vector3(1,0,1),Vector3(1,0,-1),Vector3(-1,0,1),Vector3(-1,0,-1)]:
        cam.position=corner*29993.
        cam.velocity=corner*500.
        cam._process(.05)
        check(absf(cam.position.x)<=29995. and absf(cam.position.z)<=29995. and cam.position.y>g.ground_height(cam.position.x,cam.position.z),"boundary")
    print("[Map] checks=",checks," errors=",errors)
    quit(int(errors>0))
