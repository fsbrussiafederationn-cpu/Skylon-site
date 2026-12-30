extends SceneTree
# Isolated test profile only. Start with XDG_DATA_HOME set to a temporary dir.
const Desk=preload("res://next/story.gd")
var g
var s
var n
var bad:=0
var count:=0
var visuals:=false
func _initialize():
    call_deferred("_test")

func check(ok:bool,where:String):
    count+=1
    if not ok:
        bad+=1
        push_error("[story] "+where)

func _wait():
    var wait:=0
    while g.starting and wait<12:
        wait+=1
        await process_frame
    await process_frame
    check(not g.starting,"launch async completion")

func _shoot():
    # The headless driver has no render target. Test the live projection
    # then inject only the recognition event in place of a rendered JPEG.
    var who:int=n._candidate()
    check(who==1,"visible subject "+str(n.code))
    if visuals:
        n.press("tag")
        await RenderingServer.frame_post_draw
        await process_frame
        await process_frame
    else:n._inspected(1)

func _image(label:String):
    if not visuals:return
    if is_instance_valid(g.hud):g.hud.queue_redraw()
    await process_frame
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg("user://"+label+".jpg",.92)

func _place(pos:Vector3):
    g.player.position=pos
    g.altitude=pos.y-g._ground(pos)
    g._follow(1.)
    g.world.reset_physics_interpolation()
    n.tick(.21)

func _chapter(i:int):
    print("[story] launching ",i)
    s.choose("flight"+str(i),1)
    await _wait()
    check(s.active==i,"chapter activation "+str(i))
    if s.active!=i:return
    n=s._north
    check(g.region==1 and g.kind==2 and g.phase=="flight","polar air start")
    n.tick(1./60.)
    if i==0:
        g.condition.integrity[2]=89.
        # Full physics to touchdown and stop, starting with nominal approach.
        for j in 5400:
            if g.phase=="end":break
            if not g.player.airborne:
                g.throttle=0.
                g.hud.brake=true
            g._physics_process(1./60.)
        print("[story] ferry ",g.player.position," ",g.reason)
    if i==1:
        check(g.condition.integrity[2]==89.,"previous chapter condition")
        for k in 3:
            _place(n._goal+Vector3(0,200.,900.))
            g.camera.look_at(n._goal)
            g.camera.reset_physics_interpolation()
            if k==0:await _image("ridge")
            await _shoot()
            n.tick(.5)
    if i==2:
        _place(n._goal+Vector3(0,110.,100.))
    if i==3:
        n.press("tag")
        check(not n._submitted,"distant delivery")
        _place(n._goal+Vector3(0,135.,210.))
        n.press("tag")
        n.tick(8.)
    if i==4:
        _place(n._goal+Vector3(0,130.,980.))
        g.camera.look_at(n._goal)
        await _shoot()
        n.tick(.3)
    if i==5:
        _place(n._goal+Vector3(0.,2.,170.))
        g.player.airborne=false
        g.player.speed=.5
        _place(Vector3(0,.12,1200))
    if i>=6:
        _place(n._beacons[0]+Vector3.UP*250.)
        _place(n._beacons[1]+Vector3.UP*240.)
        check(n._clues==2 and n._radius<320. and n._observed.size()>=2,"ground clues")
        _place(n._beacons[2]+Vector3(0,65,278))
        g.camera.look_at(n._beacons[2])
        check(n._candidate()==2,"false station inspection")
        n._inspected(2)
        _place(n._goal+Vector3(0,200,810))
        if i==8:
            n._flash.hide()
            check(n._candidate()==0,"no light, no evidence")
            n._flash.show()
        g.camera.look_at(n._goal)
        await _shoot()
        check(n._confirmed,"accepted photograph")
        n.press("flare")
        check(not n._confirmed and n._call<0,"keep looking")
        n._inspected(1)
        n.press("tag")
        n.press("tag")
        check(n._follow and n._call>=0,"follow rescue vehicle")
        for j in 900:
            n.tick(.1)
            if j==103:await _image("vehicle"+str(i))
            if g.phase=="end":break
        await process_frame
        check(s.prefs.result.complete and s.prefs.result.response>0 and n._subject_on_board,"operation finished")
        if i==8:await _image("report")
    check(g.phase=="end" and s._best(i),"completed "+str(i))
    g.to_menu()
    await process_frame

func _test():
    visuals=DisplayServer.get_name()!="headless"
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_process(false)
    g.set_physics_process(false)
    g.quality=0
    g.simulation=0
    g.adaptive=false
    s=g.up.story
    s.prefs.clear()
    check(s.pages().size()==4,"desk pages")
    check(not s._open(1),"chapter order")
    for i in [0,2,1,3,4,5,6,7,8]:
        await _chapter(i)
    check(s.prefs.fields==[2,1] and s.prefs.ending==0,"branch")
    if not visuals:
        s.choose("town",1)
        await _chapter(3)
        await _chapter(5)
        check(s.prefs.ending==1,"second ending")
        s.choose("flight7",1)
        await _wait()
        n=s._north
        _place(n._beacons[0]+Vector3.UP*250.)
        _place(n._beacons[1]+Vector3.UP*240.)
        g.plus.emit("suspend")
        g.save_state()
        g.to_menu()
        await process_frame
        s.choose("continue",1)
        await _wait()
        check(s._north._clues==2 and s._north._observed.size()>=2,"resume rescue")
        g.to_menu()
        await process_frame
    if visuals:
        check(s.prefs.album.size()>=7,"stored in album")
        s.choose("diary",1)
        await _image("journal")
        s._logbook.queue_free()
        await process_frame
    g.screen._click("board")
    var board=g.screen.editor
    board._select(13)
    board._action("pin")
    check(board._order(1)[0]==13,"board pin")
    board._action("pin")
    board._action("desk")
    check(g.plus.opened and g.plus.active=="story" and g.plus.index==2,"board to search")
    g.plus.close_panel()
    await process_frame
    s._selected=0
    s._filter="роз"
    check(s._visible().has(22)==false,"cyrillic filter")
    s._filter="Разбег"
    check(s._visible()==[10],"single result")
    s.choose("fav",1)
    s._filter=""
    check(s._visible()[0]==10,"pin")
    s.choose("append",1)
    s._selected=1
    s.choose("append",1)
    s._selected=2
    s.choose("append",1)
    s.choose("append",1)
    check(s.prefs.route.size()==3,"queue cap")
    s.choose("queue",1)
    await _wait()
    check(g.mission==10 and g.director!=null,"queue launch")
    g.director._complete(true,"Зачёт")
    check(s.again_label()=="ДАЛЕЕ  ›","queue handoff")
    g.screen._click("again")
    await _wait()
    check(g.mission==s.prefs.route[1],"queue advances")
    if g.phase=="taxi":g.action("skip")
    g.director.tick(.016)
    var at:Vector3=g.player.position
    g.plus.emit("suspend")
    g.save_state()
    var store:=ConfigFile.new()
    check(preload("res://career/profiles.gd").read(store)==OK,"load slot")
    var stored:Dictionary=store.get_value("tablet","preferences").story
    check(stored.checkpoint.leg.transform.origin.distance_to(at)<.1,"checkpoint persisted")
    g.to_menu()
    await process_frame
    s.prefs.checkpoint=stored.checkpoint
    s.choose("continue",1)
    await _wait()
    check(g.player.position.distance_to(at)<.1 and g.mission==s.prefs.route[1],"resume after suspend")
    g.player.position.x+=110.
    g.action("pause")
    s.choose("rewind",1)
    check(s.training and not g.paused and at.distance_to(g.player.position)<.001,"rehearsal")
    var coins:int=g.gold
    var xp:int=g.xp
    var stats:Dictionary=g.campaign.duplicate(true)
    g.director._complete(true,"Тренировка")
    check(coins==g.gold and xp==g.xp and stats==g.campaign,"no training reward")
    g.to_menu()
    check(not s.training and g.records!=null,"records restored")
    var last:Dictionary=s.prefs.last.duplicate()
    s.choose("last",1)
    await _wait()
    check(g.mission==last.mission and g.kind==last.kind and g.region==last.region,"last flight")
    g.to_menu()
    g.queue_free()
    await process_frame
    # The mixer releases the last hangar.mp3 playback asynchronously.
    # Headless frames can finish before the next audio buffer is mixed.
    await create_timer(.48, true, false, true).timeout
    print("[STORY] tests=",count," errors=",bad," render=",visuals)
    quit(1 if bad>0 else 0)
