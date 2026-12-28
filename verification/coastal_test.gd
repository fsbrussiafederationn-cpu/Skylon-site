extends "res://verification/map_test.gd"
var region:=4
var world:Node3D
var region_world
var ground_map
func _test():
    world=preload("res://valley.tscn").instantiate()
    ground_map=world.get_node("Terrain")
    ground_map.region=region
    world.get_node("Forest").region=region
    root.add_child(world)
    region_world=preload("res://maps/regions.gd").new()
    world.add_child(region_world)
    region_world.setup(self)
    var bay=region_world.city
    check(bay.lots>1300,"districts")
    check(bay.ruins>40,"ruined quarter")
    check(bay.palms>3100,"riverfront")
    check(bay.buildings>=4000,"coast buildings")
    check(region_world.get_node("Meridian").get_child_count()<105,"batch count")
    for batch in region_world.get_node("Meridian").get_children():
        check(batch is MultiMeshInstance3D and batch.visibility_range_end>0.,"batch culling")
        check(batch.material_override==bay.material,"shared material")
    for key in ["Пальмовый бульвар","Арена","Марина","Руины квартала","Порт","Шпиль","Экспресс","Створки","Виадук"]:
        check(region_world.features.has(key),"missing "+key)
    var p:Vector3=region_world.features["Шпиль"]-Vector3.RIGHT*17.
    var high:float=region_world.roof_height(Vector2(p.x,p.z))
    check(high>650.,"spire")
    check(region_world.hit_structure(p+Vector3(-160,275,0),p+Vector3(160,275,0)),"spire transit")
    check(not region_world.hit_structure(p+Vector3(-160,high+9.,0),p+Vector3(160,high+9.,0)),"sky clearance")
    check(region_world.roof_height(Vector2(11155,5890))>58.,"cruise liner")
    check(region_world.roof_height(Vector2(11020,5700))>-11.,"marina")
    for v in [Vector2.ZERO,region_world.EXTRA[0],region_world.EXTRA[1]]:
        var point:=Vector3(v.x,.1,v.y)
        check(not region_world.hit_structure(point-Vector3.BACK*1750.,point+Vector3.BACK*1750.),"runway obstruction")
    world.get_node("Sun").light_energy=.21
    region_world._process(1.)
    check(bay.material.get_shader_parameter("nocturnal")>.96,"night illuminations")
    print("[Coast] checks=",checks," errors=",errors)
    world.free()
    quit(1 if errors>0 else 0)
