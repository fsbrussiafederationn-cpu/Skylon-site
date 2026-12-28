extends SceneTree
func _initialize():
    var craft=preload("res://planes/aircraft.gd").new()
    root.add_child(craft)
    var checks:=0
    for k in 3:
        craft.setup(k)
        for tier in [0,1,2,3,2,1,0]:
            craft.set_quality(tier)
            var found:=0
            var glass:=0
            var desired:=4096 if tier==3 and k!=2 else 2048
            for piece in craft._visual.find_children("*","MeshInstance3D",true,false):
                for i in piece.mesh.get_surface_count():
                    var m=piece.get_active_material(i) as ShaderMaterial
                    if m and m.shader.resource_path.ends_with("airframe.gdshader"):
                        var livery=m.get_shader_parameter("livery")
                        var finish=m.get_shader_parameter("finish")
                        assert(livery.get_width()==desired)
                        assert((finish!=null)==(tier>=2))
                        found+=1
                        checks+=2
                    if m and m.shader.resource_path.ends_with("canopy.gdshader"):glass+=1
            print(k," ",tier," details ",found," glass ",glass)
            assert(glass>0 or k==2)
            assert(found>0)
            checks+=2
        craft.setup(k,true)
        craft.set_quality(3)
        assert(craft._visual.get_child(0).get_surface_override_material(0)==null)
        checks+=1
    print(checks," ok")
    craft.free()
    quit()
