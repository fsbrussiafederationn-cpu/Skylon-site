extends "res://verification/map_test.gd"
## Run from the project root using godot --headless --script verification/maps_test.gd
var world:Node3D
var region:int
var region_world
var ground_map
var nav_points:Array=[]
var trial
var player

func _test():
    var unique:Dictionary={}
    var service:={"zones":{0:{0:1,29:1<<29}}}
    for i in 2:preload("res://next/pilot.gd").upgrade_cells(service)
    check(service.zones[0]=={15:1<<15,44:1<<44},"legacy 1 km exploration retained once")
    for id in 5:
        region=id
        world=preload("res://valley.tscn").instantiate()
        ground_map=world.get_node("Terrain")
        ground_map.region=id
        world.get_node("Forest").region=id
        root.add_child(world)
        region_world=preload("res://maps/regions.gd").new()
        world.add_child(region_world)
        region_world.setup(self)
        await physics_frame
        await physics_frame
        var atlas=region_world.thumbnail(id)
        check(atlas!=null and atlas.get_width()>300,"map card")
        check(ground_map.patches.size()==400,"missing tiles")
        _seams(ground_map)
        var physics:PhysicsDirectSpaceState3D=world.get_world_3d().direct_space_state
        _rim(ground_map,physics)
        var signature:=0
        for i in 400:
            var x:=-15000.+float(i%20)*1500.+677.9
            var z:=-15000.+floori(i/20.)*1500.+809.3
            var terrain:float=ground_map.ground_height(x,z)
            signature+=int(terrain)
            var hit:=physics.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,6000,z),Vector3(x,-400,z)))
            var err:=absf(hit.position.y-terrain) if hit.has("position") else 10000.
            check(err<.05,"physics mismatch "+str(i)+" delta "+str(err))
        unique[signature]=true
        var chart=preload("res://flight/chart.gd").new()
        chart.game=self
        chart.visible=false
        root.add_child(chart)
        for label in region_world.features:
            var v:Vector3=region_world.features[label]
            var point:=Vector2(v.x,v.z)
            chart._pick(chart._point(point))
            check(chart._spot.is_equal_approx(point),"chart snap "+label)
        for field in [Vector2.ZERO,region_world.EXTRA[0],region_world.EXTRA[1]]:
            var start:=Vector3(field.x,0,field.y)
            check(not region_world.hit_structure(start+Vector3.BACK*1750.,start+Vector3.FORWARD*1750.),"runway obstruction")
            if field!=Vector2.ZERO:
                var tower:=start+Vector3(172,18,-140)
                check(region_world.roof_height(Vector2(tower.x,tower.z))>=44.,"roof")
                check(region_world.hit_structure(tower+Vector3(0,0,-40),tower+Vector3(0,0,40)),"tower")
                check(region_world.on_strip(start+Vector3(30,0,-1510)),"touchdown")
                check(not region_world.on_strip(start+Vector3(44,0,0)),"overrun")
            for x in [-30,0,30]:
                for z in range(-1499,1500,31):
                    var p:=start+Vector3(x,0,z)
                    var hit:=physics.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p+Vector3.DOWN))
                    check(hit.has("position") and absf(hit.position.y-.12)<.002,"runway support "+str(p))
                    check(absf(ground_map.ground_height(p.x,p.z))<.04,"datum")
        check(region_world.features.size()>=5,"landmarks")
        print("region=",region," batches=",region_world.get_child_count()-2," sites=",region_world.features)
        chart.free()
        world.free()
    check(unique.size()==5,"terrain diversity")
    print("regions checks=",checks," errors=",errors)
    quit(1 if errors>0 else 0)

func _seams(g):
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

func _rim(g,space:PhysicsDirectSpaceState3D):
    var ray_error:=0.
    var seam_error:=0.
    var count:=0
    var seams:=0
    for z in g.TILES:
        for x in g.TILES:
            var i:int=z*g.TILES+x
            var side:int=g.outer_sizes[i]
            if not side:continue
            count+=1
            var a:Vector2=Vector2(x,z)*g.WIDE-Vector2.ONE*g.HALF
            var p:=a+Vector2(807.6,1937.2)
            var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,6000,p.y),Vector3(p.x,-400,p.y)))
            ray_error=maxf(ray_error,absf(hit.position.y-g.ground_height(p.x,p.y)) if hit.has("position") else INF)
            # Sample both fine and coarse edges at 60 m intervals, including
            # all joins with the original 1.5 km tiles.
            for j in 51:
                var b:=float(j)*(side-1)/50.
                var lo:=mini(int(b),side-2)
                for k in 4:
                    var index:int=[lo*side,(lo+1)*side-1,lo,(side-1)*side+lo][k]
                    var sample:float=lerpf(g.outer[i][index],g.outer[i][index+(side if k<2 else 1)],b-lo)
                    var edge:Vector2=a+[Vector2(0,60*j),Vector2(g.WIDE,60*j),Vector2(60*j,0),Vector2(60*j,g.WIDE)][k]
                    seam_error=maxf(seam_error,absf(g.ground_height(edge.x,edge.y)-sample))
                    seams+=1
    print("[District] ",region," outer tiles=",count," ray delta=",ray_error," seam samples=",seams," gap=",seam_error)
    check(count==300,"outer ring complete")
    check(ray_error<.05,"physics follows expanded map")
    check(seam_error<.001,"crack-free adaptive border")
    var reg=preload("res://maps/registry.gd")
    for slot in 4:
        var name:String=reg.LABELS[region][slot]
        check(region_world.features.has(name),"missing landmark "+name)
        var at:Vector2=reg.site(region,slot)
        check(at.abs().x>15000. and at.abs().y>15000.,"in new quadrant")
        if slot==1:at+=Vector2(238.,238.)
        if slot==0:
            var towers:=0
            for roof in region_world.roofs():
                if at.distance_to(roof)<1000.:towers+=1
            check(towers>120,"city density")
        else:check(region_world.roof_height(at)>g.ground_height(at.x,at.y)+5.,"solid landmark "+name)
