extends SceneTree
# Linux: XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . --script res://verification/pilot6_test.gd
const Store=preload("res://career/profiles.gd")
var g
var checks:=0
var failures:=0
func _initialize():call_deferred("_start")
func check(test:bool,label:String):
    checks+=1
    if not test:
        failures+=1
        push_error("Pilot: "+label)

func wait_scene():
    for i in 5:await process_frame
    g=current_scene
    g.set_physics_process(false)

func _start():
    if FileAccess.file_exists(Store.INDEX) or FileAccess.file_exists(Store.dir()+Store.MAIN) or FileAccess.file_exists(Store.dir()+Store.BACKUP) or DisplayServer.get_name()!="headless":
        push_warning("pilot6_test requires an empty temporary user:// and --headless")
        quit(2)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    current_scene=g
    g.set_physics_process(false)
    g.quality=0
    g.callsign="Штурман"
    g.gold=1200
    g.kind=0
    g.save_state()
    var serial=g.service.serial
    var m=g.up.pilot
    var initial=m.pages()
    check(initial.size()>=8,"all pilot pages")
    for key in initial:check(initial[key].size()<=7,key)
    m._date("2024-02-29")
    check(m._daily_list()[0][2]=="2024-02-29","leap day")
    m._date("2024-02-30")
    check(m._daily_list()[0][2]=="2024-02-29","bad date")
    m._day=m._today()
    m.prefs.days=3
    m.prefs.minutes=1
    m.prefs.land=1
    m.choose("goal_start",1)
    check(not g.service.has("personal"),"confirmation")
    m.choose("goal_start",1)
    check(g.service.personal.deadline==m._day+2,"UTC deadline")
    g.records._earned={"takeoff":true,"fleet":true,"high":true}
    for i in 3:m.choose("pin"+str(i),1)
    check(g.service.pins==[0,1,7],"medals owned and unique")
    var dir=Store.dir()+"photos/"
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
    var im=Image.create(100,50,false,Image.FORMAT_RGB8)
    im.fill(Color.LIGHT_BLUE)
    check(im.save_jpg(dir+"flight-test.jpg")==OK,"album fixture")
    g.screen._click("career")
    var u=g.screen.editor
    u._select_photo(1)
    check(g.service.id_photo=="flight-test.jpg" and u._face!=null,"ID photo")
    u._action("tab/1")
    u._action("studio")
    var plane:int=u._plane
    var item:Dictionary=g.service.fleet[plane]
    item.dust=.6
    var original=item.looks[0].duplicate(true)
    for act in ["slot/2","paint/1","wing/1","body/1","tail/1","helmet/1","crest/1","label","save"]:u._action(act)
    check(item.looks[0]==original,"other saved slot unchanged")
    check(item.preset==2 and item.looks[2].label and item.looks[2].helmet==2,"saved look")
    u._action("slot/0")
    u._action("slot/2")
    check(u._skin==1 and u._art.crest==1,"look recall")
    u._action("compare")
    check(u._compare==.5,"split comparison")
    u._action("wash")
    u._action("canopy")
    u._process(.5)
    check(item.dust>0. and item.dust<.6 and u._canopy>0. and u._canopy<1.,"animated washing and canopy")
    u._process(2.)
    check(item.dust==0. and u._canopy==1.,"finish wash and canopy")
    u.back()
    u.back()
    await process_frame
    m.choose("height",1)
    m.choose("side",1)
    m.choose("fov",1)
    m.choose("visor",1)
    check(m.prefs.height0==1 and m.prefs.side0==3 and m.prefs.fov0==72 and not m.prefs.has("height1"),"per-plane eye controls")
    g.free_flight=true
    g.practice_start=2
    g.weather=0
    g.range_mode=false
    g.contract=-1
    g.mission=-1
    g.launch()
    for i in 4:await process_frame
    g.distance_mode=2
    m.choose("timer",1)
    m.step(.5)
    m.choose("lap",1)
    m.step(.25)
    check(g.cabin.chrono==.75 and g.cabin.lap==.5,"stopwatch running")
    m.choose("timer",1)
    m.step(.5)
    check(g.cabin.chrono==.75,"stopwatch stopped")
    check(g.service.zones[g.region].size()==1,"exploration bitmap")
    for i in 12:g._follow(.1)
    check(g.camera.fov==72. and g.cabin._visor_angle==1.,"cabin FOV and visor")
    var touch:=InputEventScreenTouch.new()
    touch.position=g.hud.get_global_transform_with_canvas()*(Vector2(.5,.70)*g.hud.size)
    touch.pressed=true
    root.push_input(touch,true)
    check(g.hud.looking,"touch on instruments captured")
    for i in 12:g._follow(.1)
    check(g.cabin._focus>.9 and g.camera.fov<41. and g.cabin._adapt>.4,"hold zoom")
    var drag:=InputEventScreenDrag.new()
    drag.position=touch.position+Vector2(50,0)
    root.push_input(drag,true)
    for i in 12:g._follow(.1)
    check(g.cabin._focus<.01,"drag releases zoom")
    g.hud.look=Vector2(.5,.91)
    for i in 16:g._follow(.1)
    check(g.cabin._board.visible and "ОТСЕЧКА" in g.cabin._board.text,"kneeboard")
    touch.pressed=false
    root.push_input(touch,true)
    check(not g.hud.looking,"touch up")
    m.choose("canopy",1)
    check(not m._open,"cannot open in flight")
    g.phase="runway"
    g.player.airborne=false
    g.player.position=Vector3(37,.12,154)
    g.player.speed=0.
    m.step(.2)
    check(g.service.fleet[0].dust>0. and g.player.grass_landing,"dirt at shoulder")
    m.choose("canopy",1)
    m.step(2.)
    check(g.craft.canopy_amount==1. and g.cabin.canopy==1. and g.sound.canopy==1.,"canopy and sound synchronised")
    g.player.speed=3.
    m.step(2.)
    check(g.craft.canopy_amount==0. and not m._open,"auto-close when moving")
    g.records._flight.seconds=62.
    g.records._flight.distance=3250.
    g.records._flight.landings=1
    g.to_menu()
    await process_frame
    check(g.service.personal.get("achieved",false),"personal objective")
    check(g.service.fleet[0].get("first","")==m._iso(m._today()),"first sortie stamp")
    check(m._daily_list()[2][2]=="1   /   0","daily log")
    check(m._month_list()[4][2]==g.NAMES[0],"favourite")
    m.choose("month",-1)
    check(m._month_list()[4][2]=="Пока нет рейсов","previous month")
    g.gold=234
    g.save_state()
    g.gold=567
    g.save_state()
    check(Store.peek(0,true).gold==234,"last good save")
    g.save_state()
    check(Store.peek(0,true).gold==234,"no-op preserves backup")
    check(Store.transfer_out(Store.TRANSFER)==OK,"export")
    var data=FileAccess.get_file_as_bytes(Store.TRANSFER)
    var next=Store.transfer_in(Store.TRANSFER)
    check(next!=null and next.get_value("pilot","gold")==567,"full profile import")
    data[data.size()-2]^=1
    Store._atomic(Store.TRANSFER,data)
    check(Store.transfer_in(Store.TRANSFER)==null,"tampered file")
    if next:
        var invalid=ConfigFile.new()
        check(invalid.parse(next.encode_to_text())==OK,"export test fixture")
        invalid.erase_section("tablet")
        Store._atomic(Store.TRANSFER,Store.export_data(invalid))
        check(Store.transfer_in(Store.TRANSFER)==null,"reject incomplete file")
        Store._atomic(Store.TRANSFER,Store.export_data(next))
    m.choose("slot1",1)
    m.choose("slot1",1)
    await wait_scene()
    check(Store.current()==1 and g.callsign=="Сокол" and g.service.serial!=serial,"independent second slot")
    check(g.service.history.is_empty() and not g.up.pilot.prefs.has("height0"),"independent stats and preferences")
    check(Store.transfer_in(Store.TRANSFER)!=null,"import into fresh profile")
    g.up.pilot.choose("slot0",1)
    g.up.pilot.choose("slot0",1)
    await wait_scene()
    check(Store.current()==0 and g.callsign=="Штурман" and g.service.serial==serial,"restore first slot")
    check(g.service.id_photo=="flight-test.jpg" and g.up.pilot.prefs.get("height0")==1,"restored customization")
    g.gold=156
    g.save_state()
    g.gold=438
    g.save_state()
    g.up.pilot.choose("recover",1)
    g.up.pilot.choose("recover",1)
    await wait_scene()
    check(g.gold==156,"restore backup from UI")
    Store._atomic(Store.dir()+Store.MAIN,"[invalid]\n".to_utf8_buffer())
    var fallback=ConfigFile.new()
    check(Store.read(fallback)==OK and fallback.get_value("pilot","gold")==438,"recover automatically")
    g.queue_free()
    for i in 2:await process_frame
    await create_timer(.48).timeout
    print("[Pilot 6] %d checks, %d failures"%[checks,failures])
    quit(1 if failures>0 else 0)
