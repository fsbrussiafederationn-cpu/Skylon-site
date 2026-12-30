extends "res://verification/avionics_test.gd"
## Standard layout on phones, extra wide screens and tablets. Uses the real
## cockpit with optional instruments and editor-sized safe areas.
func run():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.quality=1
    await fly(0,{},true,true)
    var h=g.hud
    h.set_anchors_preset(Control.PRESET_TOP_LEFT)
    for range_mode in [true,false]:
        g.range_mode=range_mode
        g.free_flight=range_mode
        for wh in [Vector2(1280,720),Vector2(1280,840),Vector2(1440,720),Vector2(1570,720),Vector2(1610,720),Vector2(1784,720),Vector2(1920,720),Vector2(1280,960)]:
            h.size=wh
            h._layout()
            for k in h._buttons:
                var rect:Rect2=h._buttons[k]
                check(h._valid(k,rect),"%s / %s / %s"%[range_mode,wh,k])
            check(h._plot_rect.get_center().x<wh.x*.16,"radar on left")
            check(h._speed_center.x<wh.x*.25 and h._height_center.x>wh.x*.75,"side gauges")
            check(h._buttons.throttle.get_center().x>wh.x*.9,"right rail")
            check(h._buttons.camera.end.x<h._buttons.pause.position.x,"separate camera and pause")
            check(h._buttons.gear.end.x<h._buttons.flap.position.x and h._buttons.flap.end.x<h._buttons.brake.position.x,"centre bank")
            g.altitude=0.
            check(h._sight().is_equal_approx(wh*Vector2(.5,.375)),"runway sight above airframe")
            g.altitude=250.
            check(h._sight().is_equal_approx(wh*.5),"centred in flight")
            check(h._hit(h._buttons.tag.get_center())==("drop" if range_mode else "tag"),"weapon by mode")
            check(h._hit(h._plot_rect.get_center())=="chart","radar hit")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[Flight panel] ",ran," checks, ",failed," failures")
    quit(int(failed>0))
