extends SceneTree
# Real touchscreen coordinates for an independent flight and gun thumb.
const Editor=preload("res://flight/layout_editor.gd")
const Profiles=preload("res://career/profiles.gd")
const DT:=1./60.
var g
var h
var checks:=0
var failed:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1

func finger(pt:Vector2,down:bool,id:=0,abort:=false):
    var e:=InputEventScreenTouch.new()
    e.position=pt
    e.index=id
    e.pressed=down
    e.canceled=abort
    root.push_input(e,true)

func move(pt:Vector2,id:int):
    var e:=InputEventScreenDrag.new()
    e.index=id
    e.position=pt
    root.push_input(e,true)

func click(box:Rect2):
    finger(box.get_center(),true,8)
    finger(box.get_center(),false,8)

func snap(key:String):
    var folder:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    if folder.is_empty():return
    g.world.reset_physics_interpolation()
    for i in 3:
        h.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(folder+key+".jpg",.96)

func edit():
    g.paused=true
    var e=Editor.new()
    e.game=g
    g.add_child(e)
    return e

func sizing():
    g.layout={}
    g.hud_scales={}
    h._layout()
    var e=edit()
    click(e._buttons.pulse)
    check(e._chosen=="pulse" and e._sizer.has("more"),"choose fire")
    for j in 6:click(e._sizer.more)
    check(e._draft_sizes.get("pulse")==130 and g.hud_scales.is_empty(),"preview 130% without saving")
    var aim:Rect2=e._buttons.pulse
    check(aim.size.x>e._defaults.pulse.size.x*1.28,"larger touch area")
    await snap("layout")
    click(e._tools.cancel)
    await process_frame
    check(g.hud_scales.is_empty() and h._buttons.pulse.size.x<aim.size.x,"cancel")
    e=edit()
    click(e._buttons.pulse)
    click(e._sizer.less)
    check(e._draft_sizes.pulse==95,"decrease")
    click(e._sizer.normal)
    check(not e._draft_sizes.has("pulse"),"single reset")
    for j in 6:click(e._sizer.more)
    click(e._buttons.stick)
    for j in 3:click(e._sizer.more)
    check(e._draft_sizes.stick==115,"stick size")
    aim=e._buttons.pulse
    click(e._tools.save)
    await process_frame
    check(is_equal_approx(h._buttons.pulse.size.x,aim.size.x) and g.hud_scales.pulse==130,"apply in flight")
    var c:=ConfigFile.new()
    check(Profiles.read(c)==OK and c.get_value("pilot","hud_scales",{})==g.hud_scales,"on disk")
    for dim in [Vector2i(1280,587),Vector2i(1520,720),Vector2i(1280,720),Vector2i(1024,768),Vector2i(800,450)]:
        root.size=dim
        await process_frame
        for key in h._buttons:
            var r:Rect2=h._buttons[key]
            check(h._valid(key,r),"safe area "+key+" "+str(dim))
        check(h._hit(h._buttons.pulse.get_center())=="pulse","touch follows size")
    root.size=Vector2i(1280,587)
    await process_frame
    g.paused=false

func run():
    root.size=Vector2i(1280,587)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.kind=1
    g.mission=-1
    await g.launch()
    h=g.hud
    g.phase="flight"
    g.player.air_start(1,Vector3(0.,1720.,1040.),0.)
    g.gear_down=false
    g.altitude=1400.
    g.alert_time=700.
    g.cam_frame=Quaternion.IDENTITY
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    await sizing()
    for i in g.traffic.bots.size():
        g.traffic.bots[i].position=g.player.position+Vector3(5200.+i*90.,100.,-2800.)
    var fire=g.pulses
    var pad:Vector2=h._buttons.pulse.get_center()
    var left:Vector2=h._pad
    finger(left,true,0)
    move(left+Vector2(-30.,-23.),0)
    var cmd:Vector2=h.stick
    finger(pad,true,1)
    move(pad+Vector2(145.,-27.),1)
    check(h._held.size()==2 and h.stick==cmd and cmd.x<-.12,"keep the left thumb")
    for j in 12:fire.tick(DT,h._fire_held)
    check(fire.held and fire.trim.x>.85 and fire.trim.y<-.08 and fire._count==2,"drag beyond pad fires continuously")
    check(fire._shots[1].axis.x>.1 and fire._shots[1].axis.y>.01,"right thumb moves the shots")
    check(h.look==Vector2.ZERO and g.tag_target==-1 and g.craft.wing.count==6,"neither swivel nor missile launch")
    var bot:Node3D=g.traffic.bots[1]
    bot.position=fire._socket()+fire.direction()*435.-Vector3.UP*1.9
    for j in 19:fire.tick(DT,true)
    check(bot.get_meta("round_hp")<3,"aimed hit off the centreline")
    await snap("fire")
    finger(pad,false,1,true)
    check(not h._fire_held and fire.trim==Vector2.ZERO and not fire.held and h.stick==cmd,"cancel gun without stick")
    finger(left,false,0)
    check(h.stick==Vector2.ZERO and h._held.is_empty(),"release")
    for j in 95:fire.tick(DT,false)
    var base:int=fire._count
    click(h._buttons.pulse)
    fire.tick(DT,false)
    click(h._buttons.pulse)
    for j in 8:fire.tick(DT,false)
    check(fire._count==base+2 and fire.direction()==-g.player.basis.z,"two short taps")
    g.up.mobile.prefs["fire_drag"]=false
    finger(pad,true,6)
    move(pad+Vector2(64.,72.),6)
    for j in 3:fire.tick(DT,true)
    check(fire.trim==Vector2.ZERO,"optional fixed gun")
    h.clear_input()
    check(not h._fire_held and not fire._pending and not fire.held,"pause clears buffered tap")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.26).timeout
    print("[Touch fire] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
