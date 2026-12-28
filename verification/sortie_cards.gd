extends SceneTree
## Offline shop thumbnails, generated directly from in-game 3D assets.
const Fleet=preload("res://fleet/catalog.gd")
func _initialize():call_deferred("_render")
func _render():
    var v:=SubViewport.new()
    root.add_child(v)
    v.size=Vector2i(832,366)
    v.world_3d=World3D.new()
    v.transparent_bg=true
    v.msaa_3d=Viewport.MSAA_4X
    v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    var e=Environment.new()
    e.background_mode=Environment.BG_COLOR
    e.background_color=Color("25384d00")
    e.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color=Color("d4ebff")
    e.ambient_light_energy=.69
    v.world_3d.environment=e
    var key:=DirectionalLight3D.new()
    key.light_energy=1.47
    key.rotation_degrees=Vector3(-52,117,-6)
    v.add_child(key)
    var rim:=DirectionalLight3D.new()
    rim.light_color=Color("ffe0ab")
    rim.light_energy=1.27
    rim.rotation_degrees=Vector3(-22,-29,0)
    v.add_child(rim)
    var cam:=Camera3D.new()
    cam.projection=Camera3D.PROJECTION_ORTHOGONAL
    v.add_child(cam)
    for id in [0,1,2,13,14,15,16]:
        var model=preload("res://planes/aircraft.gd").new()
        v.add_child(model)
        model.setup(id)
        model.set_flying(true)
        if Fleet.jet(id):model.show_slots()
        var pivot:=Vector3(0.,1.65 if id==2 else 2.34 if id<=14 else 2.45,0.)
        cam.position=pivot+Vector3(56,16,-24)
        cam.look_at(pivot)
        cam.size=[9.95,9.95,5.65][id] if id<3 else [10.90,7.88,12.26,10.66][id-13]
        await process_frame
        await RenderingServer.frame_post_draw
        var px=v.get_texture().get_image()
        print(id,"   ",px.get_used_rect())
        px.resize(432,190,Image.INTERPOLATE_LANCZOS)
        assert(px.save_webp("res://fleet/cards/%02d.webp"%id,true,.95)==OK)
        px.save_png(OS.get_environment("W")+"/out/card%d.png"%id)
        model.free()
    quit()
