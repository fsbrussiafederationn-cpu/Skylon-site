extends SceneTree
# End-to-end menu, pilot.cfg migration, live settings and slalom rewards.
# Use the temporary XDG_DATA_HOME provided by verification/check.sh.
const FILE := "user://pilot.cfg"
const DT := 1./60.
const LEGACY := {"kind":1,"handling":1.2,"assist":false,"invert":true,"volume":.3,
    "read_notice":true,"free_flight":false,"xp":72,"gold":200,"runs":5,"wins":1,
    "best":5,"total":225.5,"practice_start":3}
var backup:=""
var fixture:=false
var checks:=0
var failures:=0
var g

func _initialize(): call_deferred("_start")

func expect(condition:bool,what:String):
    checks+=1
    if not condition:
        failures+=1
        push_error(what)

func _finalize():
    if not fixture:return
    var path:=ProjectSettings.globalize_path(FILE)
    if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
    if backup!="" and DirAccess.rename_absolute(backup,path)!=OK:
        push_error("Could not restore isolated test profile "+backup)

func boot():
    if is_instance_valid(g):
        g.queue_free()
        await process_frame
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame

func click(key:String):
    g.screen._click(key)

func edit_profile():
    click("profile")
    click("edit")
    g.screen.name_field.text="   "
    click("confirm_name")
    expect(g.screen.panel=="edit" and g.callsign=="Сокол","reject blank name")
    g.screen.name_field.text="  Полюс  "
    click("emblem4")
    expect(g.screen.edit_badge==0,"locked emblem not available in editor")
    click("emblem2")
    click("confirm_name")
    expect(g.screen.panel=="dossier" and g.callsign=="Полюс" and g.badge==2,"apply name and emblem")
    click("edit")
    g.screen.name_field.text="Отмена"
    click("emblem0")
    g.screen.back()
    expect(g.callsign=="Полюс" and g.badge==2,"cancel edits")
    click("tab3")
    click("emblem5")
    click("equip")
    expect(g.gold==200 and g.badge==2 and 5 not in g.badges_owned,"insufficient funds")
    click("emblem3")
    expect(g.gold==200 and g.badge==2,"preview without billing")
    click("equip")
    expect(g.gold==50 and g.badge==3,"purchase and equip")
    for n in [2,3]:
        click("emblem"+str(n))
        click("equip")
        expect(g.gold==50 and g.badge==n and g.badges_owned.count(3)==1,"no duplicate charge")
    click("back")

func configure():
    click("settings")
    for i in 4:
        click("grade"+str(i))
        expect(g.quality==i,"quality in menu")
        click("fps"+str(i))
        expect(Engine.max_fps==30 and g.fps_cap==[30,60,90,120][i],"apply FPS cap")
    click("fps_show")
    click("back")
    expect(Engine.physics_ticks_per_second==60 and g.show_fps,"fixed physics and frame counter")
    expect(g.Graphics.dimensions(3,Vector2i(2400,1080))==Vector2i(3840,1728),"keep wide mobile aspect")
    expect(g.Graphics.dimensions(1,Vector2i(1280,720))==Vector2i(1280,720),"no extra pixels on FHD")
    click("events")
    click("dot2")
    click("back")

func launch_slalom():
    click("start")
    click("launch")
    for i in 4: await process_frame
    expect(g.phase=="flight" and g.trial!=null and not g.traffic,"solo timed flight")
    expect(g.surface.size==Vector2i(3840,2160) and g.flight_view.texture==g.surface.get_texture(),"4K scene texture")
    expect(g.trial.passed==0 and g.trial.elapsed==0.,"timer off before gate one")

func live_changes():
    g.action("pause")
    click("settings")
    click("grade0")
    expect(g.surface.size==Vector2i(1280,720) and g.fps_cap==120 and Engine.max_fps==20,"HD with unchanged high cap")
    click("fps1")
    click("grade3")
    expect(g.surface.size==Vector2i(3840,2160) and g.fps_cap==60 and Engine.max_fps==20,"4K with independent 60 cap")
    click("fps3")
    g.screen.back()
    expect(g.paused and g.screen.panel=="pause","settings return to pause")
    g.screen.back()
    expect(not g.paused and Engine.max_fps==120,"resume after changes")

func finish_trial(seconds_per_gate:float,record:bool):
    # Controlled crossing fixture for timing and reward accounting only.
    # trial_test.gd separately flies the entire route via the control inputs.
    var t=g.trial
    var xp:int=g.xp
    var gold:int=g.gold
    var completed:int=g.trial_wins
    for center in t.centers:
        g.player.position=center
        t.tick(seconds_per_gate,g.player)
    g._physics_process(DT)
    expect(g.phase=="end" and t.done and t.passed==12,"automatic finish")
    expect(g.trial_record==record and g.trial_wins==completed+1,"personal record flag and completion")
    expect(g.gold==gold+125 and g.xp==xp+50 and g.reward==125,"slalom payout")
    g._physics_process(DT)
    click("menu")
    expect(g.gold==gold+125 and g.xp==xp+50 and g.trial==null,"no duplicate on return to menu")

func _start():
    if DisplayServer.get_name()!="headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
        push_error("Use verification/check.sh with an isolated user directory")
        quit(1)
        return
    var path:=ProjectSettings.globalize_path(FILE)
    if FileAccess.file_exists(path):
        backup=path+".career-test-"+str(OS.get_process_id())
        if FileAccess.file_exists(backup) or DirAccess.rename_absolute(path,backup)!=OK:
            quit(1)
            return
    fixture=true
    var c:=ConfigFile.new()
    for k in LEGACY:c.set_value("pilot",k,LEGACY[k])
    expect(c.save(FILE)==OK,"save 0.3 fixture")
    await boot()
    expect(c.load(FILE)==OK,"read migrated profile")
    for k in LEGACY:
        expect(g.get(k)==LEGACY[k] and c.get_value("pilot",k)==LEGACY[k],"migrate "+k)
    expect(g.quality==1 and g.fps_cap==60 and Engine.max_fps==30,"display defaults")
    edit_profile()
    configure()
    await boot()
    expect(g.callsign=="Полюс" and g.badge==3 and 3 in g.badges_owned and g.gold==50,"reopen pilot")
    expect(g.quality==3 and g.show_fps and g.fps_cap==120 and Engine.max_fps==30 and g.slalom,"reopen settings")
    await launch_slalom()
    live_changes()
    g.records.tick(g.player,4501.,DT)
    expect(g.xp==107 and g.gold==125 and g.records.medals()[1].earned and g.toast_left>0.,"first altitude award")
    finish_trial(8.,true)
    await boot()
    expect(g.records_time==[0.,88.,0.] and g.trial_wins==1,"persist aircraft time")
    expect(g.records.recent.size()==1 and g.records.recent[0].won,"persist logbook")
    await launch_slalom()
    g.records.tick(g.player,4600.,DT)
    expect(g.xp==157 and g.gold==250 and g.records.medals()[1].earned,"award once across launches")
    finish_trial(9.,false)
    expect(g.records_time==[0.,88.,0.],"slower finish retains best")
    click("hangar")
    click("plane2")
    click("back")
    await launch_slalom()
    finish_trial(21.,true)
    await boot()
    expect(g.records_time==[0.,88.,231.] and g.trial_wins==3,"per-aircraft records")
    expect(g.runs==8 and g.wins==1 and g.records.recent.size()==3,"separate slalom and standard wins")
    expect(g.gold==500 and g.xp==257 and g.best==5,"final earnings and old best")
    g.queue_free()
    await create_timer(.48).timeout
    print("[Career] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
