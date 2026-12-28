extends "res://verification/map_test.gd"
## Fresh profile. On a graphical run capture the real menu and flight controls.
const Course=preload("res://physics/syllabus.gd")
const Cues=preload("res://physics/instruction.gd")
const Fleet=preload("res://fleet/catalog.gd")
const DT:=1./60.
var g
var a
var gl:=DisplayServer.get_name()!="headless"

func snap(tag:String):
    if not gl:return
    var playing:bool=g.phase!="menu" and not g.paused
    if playing:g.hud.queue_redraw()
    else:g.screen.queue_redraw()
    for i in 3:await process_frame
    await RenderingServer.frame_post_draw
    if playing:
        var slot:Rect2=a.instructor.band(g.hud)
        for k in g.hud._buttons:
            if k!="skip":check(not slot.intersects(g.hud._buttons[k]),"instructor panel overlaps "+k)
        check(not g.hud._instruments_rect.intersects(slot),"telemetry clear")
    else:
        var buttons:Dictionary=g.screen.buttons
        var names:=buttons.keys()
        for i in names.size():
            var r:Rect2=buttons[names[i]]
            check(Rect2(Vector2.ZERO,g.screen.size).grow(1.).encloses(r),tag+" outside "+names[i])
            for j in i:check(not r.intersects(buttons[names[j]].grow(-1.5)),tag+" overlap "+names[i]+"/"+names[j])
    var dest:=OS.get_environment("W")+"/out/trainer-%d-%s.jpg"%[root.size.x,tag]
    root.get_texture().get_image().save_jpg(dest,.96)

func tap(pos:Vector2):
    var event:=InputEventScreenTouch.new()
    event.index=3
    event.pressed=true
    event.position=pos
    root.push_input(event,true)
    event.pressed=false
    root.push_input(event,true)

func start(id:int,ex:int,guided:=true):
    g.screen._select(id)
    g.screen._click("academy")
    check(g.screen.panel=="academy","school from menu")
    var school=g.screen.academy
    g.screen._click("drill_%d"%ex)
    check(school.ex==ex,"selected")
    for j in 4:
        g.screen._click("read_%d"%j)
        check(school.step==j,"gesture %d"%j)
    g.screen._click("step_ahead")
    check(school.step==0,"gesture wrap")
    if ex==8:g.screen._click("read_1")
    await snap("brief%d"%ex)
    if guided:
        var clip=school.example
        check(school.example_available,"bundled demonstration")
        g.screen._click("watch_step")
        if clip.active:
            check(clip.playing and clip.duration>1.,"playable example")
            g.screen._click("movie_run")
            check(not clip.playing,"pause example")
            g.screen._click("movie_part_2")
            check(clip.step==2 and not clip.playing,"jump straight to a step")
            g.screen._click("movie_part_0")
            check(clip.step==0 and clip.seconds==0.,"first step never skipped")
            g.screen._click("movie_mode")
            g.screen._click("movie_run")
            for frame in 100:
                clip.tick(g.screen,.1)
                if not clip.playing:break
            check(clip.step==1 and not clip.playing,"stop automatically at the next step")
            g.screen._click("movie_mode")
            clip.seek(g.screen,.36)
            await snap("example%d"%ex)
            if gl:
                var track:Rect2=clip._track
                tap(track.position+track.size*Vector2(.6,.5))
                check(absf(clip.seconds/clip.duration-.6)<.01,"touch scrub")
            g.screen._click("movie_rate")
            g.screen._click("movie_camera")
            clip.seek(g.screen,.51)
            await snap("camera%d"%ex)
            check(clip._view==1 and clip._hull.is_conformal(),"view from behind")
            g.screen.back()
            check(not clip.active and g.screen.panel=="academy","back to lesson")
            g.screen._click("watch_step")
        else:check(false,"load example")
    g.screen._click("practice" if guided else "exam")
    for j in 15:
        await process_frame
        if not g.starting and g.phase!="menu":break
    check(a.training and a._exercise==ex and g.phase=="flight","started "+str(id))
    check(a.instructor.waiting==guided and a.instructor.exam!=guided,"guided start")
    check(absf(g.player.speed-Course.entry_speed(id,ex))<.2,"briefing speed")
    var position:Vector3=g.player.position
    for i in 24:g._physics_process(DT)
    if guided:
        check(g.player.position.is_equal_approx(position) and g.clock==0.,"can read before starting")
        await snap("first%d"%ex)
        tap(a.instructor.band(g.hud).get_center())
        check(not a.instructor.waiting,"tap to start")
    g._physics_process(DT)
    check(g.clock>0.,"live")
    var time:bool=a.slow
    tap(g.hud._buttons.flare.get_center())
    check(a.slow!=time,"slow motion")
    tap(g.hud._buttons.flare.get_center())
    check(a.slow==time,"normal time")
    await snap("fly%d"%ex)
    tap(a.instructor.band(g.hud).get_center())
    check(g.paused and g.screen.panel=="academy","quick guide")
    check(g.screen.academy.ex==ex and g.screen.academy.step==a.instructor.index,"right checkpoint")
    await snap("guide%d"%ex)
    g.screen._click("resume")
    check(not g.paused and g.phase=="flight","back in air")

func _test():
    if FileAccess.file_exists("user://pilot.cfg"):
        push_error("Use an isolated test directory.")
        quit(2)
        return
    const Replay=preload("res://physics/example.gd")
    var replay=Replay.new()
    for cardinal in [0,90,180,270]:
        check(Replay.heading_degrees(Basis(Vector3.DOWN,deg_to_rad(cardinal)))==cardinal,"course agrees with compass")
    for id in Fleet.COUNT:
        var listed:=Course.ordered(id)
        check(listed.size()==Course.available(id).size(),"same options")
        for ex in listed:
            check(replay.load_flight(id,ex) and replay.duration>1.,"recording %d / %d"%[id,ex])
            if ex==12:
                check(Replay.heading_degrees(Basis(replay._rotation(0)))==0,"pedal demonstration starts north")
                check(absi(180-Replay.heading_degrees(Basis(replay._rotation(replay._last))))<=5,"pedal demonstration ends south")
            check(replay.chapters.locate(0.)==0 and replay.chapters.locate(replay._last)==3,"all four steps")
            for part in 4:
                var sample:int=replay.chapters.starts[part]
                check(sample<replay._last and replay.chapters.locate(sample)==part,"accurate step marker")
            check(ex in Course.available(id) and (ex>=11)==Fleet.rotor(id),"compatible")
            check(Cues.LABEL[ex].size()==4 and Cues.CUES[ex].size()==4 and Cues.EXPLAIN[ex].size()==4,"complete")
            for step in 4:
                check(Cues.CUES[ex][step]!="" and Cues.EXPLAIN[ex][step].length()>15,"action and outcome")
    check(Cues.stick("pull",false)==Vector2.DOWN and Cues.stick("pull",true)==Vector2.UP,"correct inversion")
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    a=g.up.aero
    g.purchases=[3,4,12]
    g.simulation=1
    g.weather=0
    g.region=0
    await process_frame
    await snap("home")
    g.invert=true
    await start(1,8)
    check("вверх" in a.instructor.message,"vertical control wording")
    g.hud.stick=Vector2.UP
    for i in 2100:
        g._physics_process(DT)
        if a._coach.stamp>0:break
    g.hud.stick=Vector2.ZERO
    check(a._coach.stars>0 and a.instructor.settled,"real loop: "+a._coach.result)
    check(a.instructor.review,"hold result")
    var score_time:float=g.clock
    g._physics_process(DT)
    check(g.clock==score_time,"result stays for reading")
    await snap("stars")
    tap(g.hud._buttons.flare.get_center())
    check(g.paused and g.screen.panel=="academy" and g.screen.academy.ex==10,"next lesson preview")
    g.screen._click("resume")
    check(not g.paused and not a.instructor.review,"leave review")
    tap(g.hud._buttons.tag.get_center())
    check(g.clock==0. and a.instructor.waiting and not a.instructor.settled,"retry from engine")
    a.instructor.waiting=false
    a._coach._abort("Вернись к горизонту")
    a.instructor.update(a,DT,true)
    check("вертикали" in a.instructor.reason,"specific correction")
    await snap("fail")
    tap(g.hud._buttons.flare.get_center())
    check(g.paused and g.screen.panel=="academy","review stalled attempt")
    g.screen._click("drill_9")
    g.screen._click("practice")
    for j in 18:
        await process_frame
        if not g.starting and not g.paused and g.phase!="menu":break
    check(a.training and a._exercise==9 and a.instructor.waiting and not g.paused,"switch exercise after a failed loop")
    g.to_menu()
    await process_frame
    g.invert=false
    await start(4,12)
    var rotor=g.player
    var pedal:=InputEventScreenTouch.new()
    pedal.index=4
    pedal.position=g.hud._buttons.right.get_center()+Vector2(35.,0.)
    pedal.pressed=true
    root.push_input(pedal,true)
    check(g.hud.rudder>.86,"touch pedal")
    for i in 800:
        if rotor.heading>=3.12 and pedal.pressed:
            pedal.pressed=false
            root.push_input(pedal,true)
        g._physics_process(DT)
        if a._coach.stamp>0:break
    print("[PEDAL] ",rotor.heading," turn=", a._coach._turns, " local=",rotor.position," pedal=",g.hud.rudder, " phase=",g.phase," status=",a.instructor.reason, " training=",a.training)
    check(a._coach.stars>0,"real pedal turn: "+a._coach.result)
    g.to_menu()
    await process_frame
    await start(0,9,false)
    check(a.instructor.cue=="" and "Самостоятельно" in a.instructor.message,"exam prompts off")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[Instructor] ",checks," checks, ",errors," errors")
    quit(int(errors>0))
