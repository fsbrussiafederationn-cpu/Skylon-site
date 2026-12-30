extends SceneTree
## Optional art bake, requires GL compatibility and a display. The exported
## game loads one small atlas, never eight extra cameras or viewports.
const Art=preload("res://flight/comet.gd")
func _initialize():call_deferred("bake")
func bake():
    var output:=OS.get_environment("RACK_ART_OUT")
    if output=="" or FileAccess.file_exists(output):
        push_error("Choose a new PNG via RACK_ART_OUT")
        quit(1)
        return
    var view:=SubViewport.new()
    view.size=Vector2i(1024,512)
    view.transparent_bg=true
    view.msaa_3d=Viewport.MSAA_4X
    view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    view.own_world_3d=true
    root.add_child(view)
    var c:=Camera3D.new()
    view.add_child(c)
    c.position.z=10.
    c.set_orthogonal(5.,.1,30.)
    for i in Art.SAMPLES.size():
        var body:=Art.new()
        view.add_child(body)
        var at:=Vector3(-2.5+5.*(i%2),1.875-1.25*(i/2),0.)
        body.show_at(at,Vector3(1.,.075,.23).normalized(),1.)
        body.rotate_object_local(Vector3.FORWARD,.57)
        body.position-=body.basis.z*2.1*(1.-Art.CUTS[i].x)
        body.material_override=Art.enamel(Art.SAMPLES[i])
    for i in 3:
        var k:=DirectionalLight3D.new()
        k.light_energy=[2.6,.72,3.8][i]
        k.light_color=[Color("fff4df"),Color("cbe5ff"),Color("93bcf1")][i]
        view.add_child(k)
        k.look_at([Vector3(-.2,-1,-.3),Vector3(-.3,.5,-1),Vector3(.1,-.48,1)][i])
    for i in 4:await process_frame
    await RenderingServer.frame_post_draw
    var result:=view.get_texture().get_image().save_png(output)
    view.queue_free()
    await process_frame
    quit(int(result!=OK))
