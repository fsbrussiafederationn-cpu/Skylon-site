extends SceneTree
var checks:=0
var bad:=0
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func run():
    var output:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    root.size=Vector2i(1280,720)
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=1
    g.free_flight=false
    g.quality=1
    g.mission=-1
    await g.launch()
    g.phase="flight"
    g.player.air_start(1,Vector3(0,1640,1010),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    g.clock=13.
    g.hint=""
    g.altitude=1640.
    g.world.reset_physics_interpolation()
    var h=g.hud
    var m=h.plot
    var pt:Vector3=g.player.position
    for b in g.traffic.bots:b.position=pt+Vector3(6100.,0.,0.)
    var b=g.traffic.bots
    b[0].position=pt+Vector3(0,0,-2000)
    b[1].position=pt+Vector3(1700,50,1890)
    b[1].set_meta("team",0)
    b[2].position=pt+Vector3(-1240.,80.,-1980)
    b[3].position=pt+Vector3(1180.,0.,275.)
    b[3].set_meta("round_hp",0)
    g.sparks.token.show_at(pt+Vector3(820,10,-440),Vector3.FORWARD,1.)
    g.sparks.response.show_at(pt+Vector3(-180,40,1070),Vector3.FORWARD,1.)
    m.capture(g,h._plot_rect)
    check(m.aircraft==3 and m.tokens==2,"3 planes + 2 flying effects")
    check(m._at[0].x==m.center.x and m._at[0].y<m.center.y,"north")
    g.player.heading=PI*.5
    m.capture(g,h._plot_rect)
    check(m._at[0].x<m.center.x and absf(m._at[0].y-m.center.y)<.01,"turn")
    g.player.heading=deg_to_rad(354.)
    h.contacts.refresh(h,.2)
    if output!="":
        for i in 3:
            h.queue_redraw()
            await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_jpg(output+"plot.jpg",.94)
    g.sparks.token.hide()
    b[0].hide()
    m.capture(g,h._plot_rect)
    check(m.aircraft==2 and m.tokens==1,"removed art")
    m._update_batches()
    check(m._planes.visible_instance_count==2 and m._clips.visible_instance_count==1 and m._lights.visible_instance_count==1,"visible batches")
    # Fill all slots to check both the pool cap and release on a quiet frame.
    for i in b.size():
        b[i].position=pt+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/b.size())*float(850+i*195)
        b[i].set_meta("round_hp",3)
        b[i].show()
    for i in m.MAX_CLIPS+3:
        var mark=g.comet_view.Slot.new()
        g.comet_view.add_child(mark)
        g.comet_view._slots.append(mark)
        mark.position=pt+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/63.)*float(250+(i*113)%5100)
    var nodes:=get_node_count()
    for i in 300:
        g.player.heading=fmod(i*.043,TAU)
        m.capture(g,h._plot_rect)
        m._update_batches()
    check(m.aircraft==20 and m.tokens==m.MAX_CLIPS,"fixed limits")
    check(get_node_count()==nodes,"stable scene")
    check(m._planes.visible_instance_count==20 and m._lights.visible_instance_count==m.MAX_CLIPS and m._clips.visible_instance_count==m.MAX_CLIPS,"full batches")
    for bot in b:bot.hide()
    for mark in g.comet_view._slots:mark.hide()
    g.sparks.response.hide()
    m.capture(g,h._plot_rect)
    m._update_batches()
    check(m._planes.visible_instance_count==0 and m._clips.visible_instance_count==0 and m._lights.visible_instance_count==0,"no stale glyphs")
    h.set_anchors_preset(Control.PRESET_TOP_LEFT)
    for mode in [0,1]:
        g.map_scale=mode
        for w in [1280,1440,1550,1600,1750]:
            h.size=Vector2(w,720)
            h._layout()
            var r:Rect2=h._plot_rect
            check(r.has_area() and h._area.encloses(r),"inside safe frame")
            check(r.end.y<h._buttons.chart.position.y and r.position.x<h._area.position.x+55. and r.size.x>=118.,"above left navigation")
            for key in h._buttons:check(not r.intersects(h._buttons[key]),"clear "+key)
            check(not r.intersects(h._mini_rect) and (mode==0 or h._mini_rect.has_area()),"both overlays")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.3).timeout
    print("[Plot] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
