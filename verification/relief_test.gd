extends "res://verification/map_test.gd"
## Render mesh checks, complementing the independent height & physics tests.
func _test():
    for zone in 5:
        var g=preload("res://terrain/terrain.tscn").instantiate()
        g.region=zone
        root.add_child(g)
        for key in ["strata","strata_n","cliff","cliff_n","cliff_ao"]:
            var layer=g.land.get_shader_parameter(key)
            check(layer is Texture2D and layer.get_width()>=1024,"Missing cliff texture "+key)
        var seams:Dictionary[Vector2i,Vector3]={}
        var matched:=0
        var tiles:=0
        var normals_checked:=0
        var sloped:=0
        for mesh in g.get_children(true):
            if not (mesh.name.begins_with("Tile_") or mesh.name.begins_with("Outer_")):continue
            tiles+=1
            var data=mesh.mesh.surface_get_arrays(0)
            var points:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
            var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
            check(points.size()==normals.size(),"Normal count on "+mesh.name)
            var size:=roundi(sqrt(points.size()))
            for i in normals.size():
                var n:=normals[i]
                if not n.is_finite() or absf(n.length_squared()-1.)>.001 or n.y<-.001:
                    check(false,"Invalid slope at "+mesh.name)
                normals_checked+=1
                if n.y<.85:sloped+=1
                if i<size or i>=points.size()-size or i%size==0 or i%size==size-1:
                    var p:Vector3=points[i]+mesh.position
                    var id:=Vector2i(roundi(p.x),roundi(p.z))
                    if seams.has(id):
                        matched+=1
                        if seams[id].distance_to(n)>.001:check(false,"Normal discontinuity "+str(id))
                    else:seams[id]=n
        check(tiles==700 and matched>20000 and sloped>0,"Incomplete terrain")
        # The dummy headless renderer does not store MultiMesh transforms.
        # Run again with GL to check every transformed point and buried root.
        var graphics:=DisplayServer.get_name()!="headless"
        var count:=0
        var exposed:=0
        var blocked:=0
        var rocks=preload("res://terrain/crags.gd")
        var forbidden=rocks._reserved(zone)
        var error:=0.
        for item in g.get_node("Outcrops").get_children():
            check(item.material_override==g.land,"Mismatched rock material")
            check(item.visibility_range_end>0.,"Missing distance limit")
            var groups:MultiMesh=item.multimesh
            count+=groups.instance_count
            if not graphics:continue
            for i in groups.instance_count:
                var transform:=groups.get_instance_transform(i)
                var pos:Vector3=item.position+transform.origin
                var root_point:Vector3=pos-transform.basis.y*rocks.ROOT_DEPTH
                if g.ground_height(root_point.x,root_point.z)<root_point.y:exposed+=1
                for rect:Rect2 in forbidden:
                    if rect.has_point(Vector2(pos.x,pos.z)):blocked+=1
                error=maxf(error,absf(pos.y-g.ground_height(pos.x,pos.z)))
        check(exposed==0 and blocked==0,"Exposed roots or obstruction")
        check(count>0 and error<.03,"Unanchored rocks")
        print("[Relief] region=",zone," normals=",normals_checked," matched=",matched,
            " steep=",sloped," outcrops=",count, " GL=",graphics, " max_anchor_error_m=",error if graphics else "n/a")
        g.free()
    print("[Relief] checks=",checks," errors=",errors)
    quit(1 if errors else 0)
