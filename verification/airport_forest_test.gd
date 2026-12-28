extends "res://verification/map_test.gd"
const Port=preload("res://airfield/logistics.gd")
var region:int
var world:Node3D
var region_world
var ground_map

func _test():
    var graphics:=DisplayServer.get_name()!="headless"
    for idx in 5:
        region=idx
        world=preload("res://valley.tscn").instantiate()
        ground_map=world.get_node("Terrain")
        ground_map.region=region
        var forest=world.get_node("Forest")
        forest.region=region
        root.add_child(world)
        region_world=preload("res://maps/regions.gd").new()
        world.add_child(region_world)
        region_world.setup(self)
        Port.new().build(world,region_world)
        for rect:Rect2 in Port.DECKS:
            var worst:=-INF
            for z in range(int(rect.position.y),int(rect.end.y),8):
                for x in range(int(rect.position.x),int(rect.end.x),8):
                    worst=maxf(worst,ground_map.ground_height(x,z))
            check(worst<.12,"Buried paving")
        for i in 4:
            var center:=Port.EAST+Vector3.BACK*(70.*i)
            check(region_world.is_apron(center),"Helipad surface")
            for x in [-15.,0.,15.]:
                for z in [-15.,0.,15.]:
                    var at:=center+Vector3(x,0,z)
                    check(not region_world.hit_structure(at,at+Vector3.UP*100.),"Helipad blocked")
        for x in [-20.,0.,20.,-165.,140.,474.]:
            check(not region_world.hit_structure(Vector3(x,.12,1378.),Vector3(x,.12,-1378.)),"Runway or taxiway blocked")
        check(region_world.roof_height(Vector2(389,1086))>94.,"Tower proxy")
        check(region_world.roof_height(Vector2(-384,-380))>21.,"Terminal proxy")
        var woods=forest.wood
        var counts:=[]
        for eye in [Vector3(700,300,-1450),Vector3(-19560,635,14010),Vector3(700,300,-1450)]:
            for i in 49:woods.advance(eye)
            check(woods.spare.size()+woods.loaded.size()==49,"Bounded stream")
            var n:=0
            var error:=0.
            for tile in woods.loaded.values():
                var batch:MultiMesh=tile.multimesh
                n+=batch.instance_count
                if not graphics:continue
                for j in batch.instance_count:
                    var pos:Vector3=tile.position+batch.get_instance_transform(j).origin
                    error=maxf(error,absf(pos.y+.32-ground_map.ground_height(pos.x,pos.z)))
                    if Port.on_tarmac(pos):check(false,"Tree at airport")
            check(error<.02,"Floating tree %.4f m"%error)
            counts.append(n)
        check(counts[0]==counts[2] and counts[0]>0,"Deterministic stream")
        print("[Woodland] region=",region," close,far,return=",counts," GL=",graphics)
        world.free()
    print("[Airport] ",checks," checks, ",errors," errors")
    quit(1 if errors else 0)
