extends SceneTree
# Isolated test data only. Prefix with XDG_DATA_HOME=/tmp/your-test-profile.
var g
var s
var checks:=0
var failures:=0
var shots:=OS.get_environment("SHOWROOM_OUTPUT")
func _initialize():call_deferred("_start")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failures+=1

func show_page(name_:String):
    for frame in 3:await process_frame
    if DisplayServer.get_name()=="headless":return
    if not shots.is_empty():
        await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        check(image.save_jpg(shots+"/"+name_+".jpg",.965)==OK,"Screenshot "+name_)
    var keys:Array=s.buttons.keys()
    for i in keys.size():
        var r:Rect2=s.buttons[keys[i]]
        check(r.position.x>=0 and r.position.y>=0 and r.end.x<=s.size.x+.1 and r.end.y<=s.size.y+.1,"visible "+keys[i])
        if s.panel=="hangar":
            for j in i:
                check(not s.buttons[keys[j]].intersects(r),"Overlap: "+keys[i]+" vs "+keys[j])
func tap(k:String):
    if DisplayServer.get_name()=="headless":
        s._click(k)
        return
    check(s.buttons.has(k),"registered "+k)
    if not s.buttons.has(k):return
    var centre:Vector2=s.buttons[k].get_center()
    for press in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.index=3
        event.position=centre
        event.pressed=press
        root.push_input(event,true)

func _start():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    s=g.screen
    g.gold=1465
    g.xp=915
    g.callsign="SOKOL"
    g.badge=5
    g.badges_owned=[0,1,2,5]
    s._select(1)
    g.quality=2
    g.apply_options()
    await show_page("lobby")
    tap("hangar")
    await show_page("hangar")
    check(s.panel=="hangar","Open")
    for n in [2,0,1]:
        tap("plane"+str(n))
        await show_page("view"+str(n))
        check(s.panel=="hangar" and g.kind==n and s.display_plane._kind==n,"Switch the real 3D model")
        tap("plane"+str(n))
        await show_page("details"+str(n))
        check(s.panel=="aircraft_info","Show profile")
        tap("done")
        await show_page("return"+str(n))
        check(s.panel=="hangar" and g.kind==n,"Return to selected aircraft")
    tap("workshop")
    for i in 3:await process_frame
    check(is_instance_valid(s.editor) and s.editor.page==1,"Workshop")
    s.back()
    await show_page("closed")
    check(s.panel=="hangar" and not is_instance_valid(s.editor),"Close workshop")
    tap("money_top")
    await show_page("medals")
    check(s.panel=="dossier" and s.tab==3,"Emblems")
    tap("back")
    await show_page("selected")
    check(s.panel=="hangar","Dossier returns to hangar")
    tap("back")
    await show_page("home")
    check(s.panel=="","Hangar back")
    g.queue_free()
    for i in 4:await process_frame
    print("[Showroom] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
