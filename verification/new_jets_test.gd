extends SceneTree
# Isolated test data only. Optionally capture transparent catalogue thumbnails.
const Fleet=preload("res://fleet/catalog.gd")
var g
var bad:=0
var checks:=0
var output:=OS.get_environment("PREVIEW_TEST_OUTPUT")
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func pilot():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.quality=1
func shot(label:String):
    if output.is_empty():return
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+label+".jpg",.94)
func run():
    root.size=Vector2i(1280,720)
    pilot()
    await process_frame
    g.gold=40000
    for id in [11,12]:
        var s=g.screen
        s.open_shop()
        s._click("jets")
        s._click("lot"+str(id))
        check(s.shop.preview==id and s.display_plane.model_id==id,"switch catalogue")
        check(s.display_plane._parts.has("WheelN") and is_instance_valid(s.display_plane._glow),"assembled rig")
        await shot("shop"+str(id))
        if not output.is_empty():
            var img:Image=s.stage.get_texture().get_image()
            img.resize(512,218,Image.INTERPOLATE_LANCZOS)
            check(img.save_webp(output+str(id)+".webp",false,.92)==OK,"thumbnail")
            for a in s.buttons:
                for b in s.buttons:
                    if a!=b:check(not s.buttons[a].intersects(s.buttons[b]),"shop overlap "+a+" "+b)
        s._click("purchase")
        check(s.shop.confirm and not g.owns_vehicle(id),"ask first")
        s._click("buy")
        check(g.owns_vehicle(id) and g.vehicle_id()==id and g.gold==(12-id)*Fleet.PRICE,"debit once")
        s._click("jet_paint")
        check(g.service.airframes[id].skin==1 and s.display_plane._custom.pattern==1,"owned colour")
        await shot("hangar"+str(id))
        s._click("plane"+str(id))
        check(s.panel=="aircraft_info","stats")
        s.back()
        g.free_flight=false
        g.mission=-1
        await g.launch()
        check(g.player.airframe==id and g.sound.airframe==id,"active airframe")
        check(g.player._profile.roll_rate==Fleet.NEW_PROFILES[id-11].roll_rate,"individual handling")
        check(g.pulses.stock.capacity==600 and g.craft._custom.pattern==1,"flight stock and livery")
        var models:={}
        for b in g.traffic.bots:models[b.get_meta("vehicle_id")]=true
        check(models.size()==5 and models.has(11) and models.has(12),"mixed 20 pilot flight")
        g.phase="flight"
        g.player.air_start(g.kind,Vector3(0,1640,1010),0.)
        g.cam_frame=Quaternion.IDENTITY
        g.gear_down=false
        g._mechanisms(2.5,Vector2.ZERO,0.)
        for frame in 60:g._physics_process(1./60.)
        check(g.player.position.is_finite() and not g.craft._gear.visible,"clean wing")
        if output!="":
            g.hud.hide()
            g.camera.position=g.player.position+Vector3(12.,17.,15.)
            g.camera.look_at(g.player.position+Vector3(0,2,1.))
            g.world.reset_physics_interpolation()
            await shot("flight"+str(id))
        g.to_menu()
        await process_frame
    g.save_state()
    g.free()
    await process_frame
    pilot()
    check(g.vehicle_id()==12 and g.owns_vehicle(11) and g.gold==0,"profile reloaded")
    check(g.service.airframes[11].skin==1 and g.service.airframes[12].skin==1,"both colour slots")
    check(g.select_vehicle(11) and g.kind==0 and g.vehicle_id()==11,"saved Su-27")
    g.queue_free()
    await create_timer(.3).timeout
    print("[New jets] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
