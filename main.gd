extends Node
const Fleet=preload("res://fleet/catalog.gd")
# Keep the original three physics slots for modes and legacy profiles.
# The separate catalogue ID controls the actual airframe and its handling.
var hangar_id:=-1
var purchases:Array=[]
var demo_id:=-1
var comet_view
const Rules=preload("res://systems/match_rules.gd")
const Stores=preload("res://systems/air_stores.gd")
var focus_ring
var _visibility_ray:=PhysicsRayQueryParameters3D.new()
var pace
func vehicle_id()->int:
    if demo_id>=3:return demo_id
    if hangar_id>=3 and hangar_id<Fleet.COUNT and hangar_id in purchases and Fleet.slot(hangar_id)==kind:
        return hangar_id
    return kind

func vehicle_name()->String:
    return Fleet.NAMES[vehicle_id()]

func owns_vehicle(id:int)->bool:
    return id>=0 and id<Fleet.COUNT and (id<3 or id in purchases)

func select_vehicle(id:int)->bool:
    if not owns_vehicle(id) or demo_id>=0:return false
    hangar_id=id if id>=3 else -1
    kind=Fleet.slot(id)
    if not Fleet.bomber(id):range_mode=false
    return true

# Promotional credit belongs to the current local pilot and travels with
# profile exports. The balance, receipt and ledger are one atomic write.
const WELCOME_G:=70000
func redeem_code(text:String)->String:
    if phase!="menu" or demo_id>=0:return "Заверши вылет и вернись в меню"
    var entered:=text.strip_edges().to_lower()
    if entered.is_empty():return "Введи промокод"
    if entered.sha256_text()!="a2ef0d453be423ac3824d26df9616248d2c55a00e550e24d2e98ea1054f4dadd":return "Промокод не найден"
    if service.get("welcome_claimed",false):return "Этот промокод уже использован"
    var previous:Array=service.ledger.duplicate()
    service.welcome_claimed=true
    gold+=WELCOME_G
    career._entry("Промокод",WELCOME_G)
    if save_state()==OK:return ""
    gold-=WELCOME_G
    service.erase("welcome_claimed")
    service.ledger=previous
    return "Профиль не сохранён. Проверь свободное место"

func buy_vehicle(id:int)->bool:
    if phase!="menu" or demo_id>=0 or id<3 or id>=Fleet.COUNT or owns_vehicle(id) or gold<sortie.price(id):return false
    var prev:=purchases.duplicate()
    var ledger:Array=service.ledger.duplicate()
    var last:=[kind,hangar_id,range_mode]
    var cost:int=sortie.price(id)
    gold-=cost
    purchases.append(id)
    select_vehicle(id)
    career._entry(Fleet.NAMES[id],-cost)
    if save_state()==OK:return true
    purchases=prev
    gold+=cost
    service.ledger=ledger
    kind=last[0]
    hangar_id=last[1]
    range_mode=last[2]
    return false

func test_flight(id:int,match_demo:=false):
    if starting or phase!="menu" or demo_id>=0 or id<3 or id>=Fleet.COUNT:return
    if save_state()!=OK:
        screen.shop.message="Не удалось сохранить профиль"
        return
    demo_id=id
    kind=Fleet.slot(id)
    mission=-1
    contract=-1
    practice_start=0
    slalom=false
    free_flight=not match_demo
    range_mode=false
    wing=0
    screen.panel="loading"
    launch()

const NAMES := ["F-15E","Су-57","Cornhusker"]
const Screen = preload("res://lobby/screen.gd")
const Aircraft = preload("res://planes/aircraft.gd")
const Pilot = preload("res://flight/player.gd")
const Airspace = preload("res://flight/traffic.gd")
const Apron = preload("res://airfield/departure.gd")
const Valley = preload("res://valley.tscn")
const Mix = preload("res://sound/audio.gd")
const Graphics=preload("res://flight/graphics.gd")
const TimeTrial=preload("res://flight/trial.gd")
var records=preload("res://flight/records.gd").new()
var trial
var slalom:=false
var records_time:=[0.,0.,0.]
var trial_wins:=0
var trial_record:=false
var callsign:="Сокол"
var badge:=0
var layout:Dictionary={}
var badges_owned:=[0,1,2]
var quality:=1
var fps_cap:=60
var show_fps:=false
var surface:SubViewport
var flight_view:TextureRect
var toast:=""
var toast_left:=0.
var _rate:=0
var _grade:=-1
var _persist_in:=-1.
const Settings=preload("res://flight/controls.gd")
const Expedition=preload("res://flight/expedition.gd")
var controls=Settings.new()
var recorder=preload("res://flight/replay.gd").Recorder.new()
var tuning:Dictionary={}
var nav_points:Array=[]
var nav
var weather:=0
var climate
const STANDARD_INSTRUMENTS:=[true,false,true,true,true,false,true,false,false,false]
var instruments:Array=STANDARD_INSTRUMENTS.duplicate()
var mix_values:Array=[1.,1.,1.,1.,1.,1.,1.,1.]
var course:=0
var course_bests:Dictionary={}
var course_splits:Dictionary={}
var contract:=-1
var fulfilled:Array=[]
var expedition

func course_times()->Array:
    if course==0:return records_time
    if not course_bests.has(course):course_bests[course]=[0.,0.,0.]
    return course_bests[course]

func profile()->Array:
    var id:=vehicle_id()
    if not tuning.has(id) or tuning[id].size()!=10:tuning[id]=Settings.DEFAULT.duplicate()
    return tuning[id]

func configure_controls():
    controls.reset(profile())
    sound.apply_mix(mix_values)
    if is_instance_valid(climate):climate.select(weather)

const Registry=preload("res://maps/registry.gd")
const Catalog=preload("res://missions/catalog.gd")
var performance=preload("res://systems/governor.gd").new()
var condition=preload("res://systems/condition.gd").new()
var thermal_guard:=true
var adaptive:=true
var show_chart:=false
var shadow_detail:=-1
var detail_clouds:=-1
var view_detail:=-1
var foliage_detail:=-1
var effective_quality:=1
var simulation:=1
var mission:=-1
var campaign:Dictionary={}
var region:=0
var wing:=0
var formation
var dynamics
var region_world
var scenery
var director
var cabin
var live_preview:=false
var hidden_ui:=false
var layout_slot:=0
var schemes:Dictionary={}
var hud_scales:Dictionary={}
var hud_opacity:Dictionary={}
var gyro:=false
var pad_enabled:=true
var look_gain:=100
var sensor_gain:=100
var service:Dictionary={}
var career=preload("res://career/pilot.gd").new()
var radio
var radio_on:=true
var rita_on:=true
var side_camera:=true
var audio_world
var minimap
var map_scale:=0
var show_state:=true
var escort
var loading_escort:=false
var escort_save:Dictionary={}
func can_resume_leg()->bool:
    for key in ["version","craft","region","weather","metres","fuel","seconds"]:
        if typeof(escort_save.get(key)) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(escort_save[key]):return false
    return (escort_save.version==1 and escort_save.craft in Fleet.JETS and owns_vehicle(escort_save.craft) and escort_save.region in range(5)
        and escort_save.weather in range(10) and escort_save.metres>0 and escort_save.metres<500000
        and fmod(escort_save.metres,10000.)==0. and escort_save.fuel>0 and escort_save.fuel<=1. and escort_save.seconds>=0.)

var range_mode:=false
var range_best:=0
var arena
var sector
var air_effects
var rivals
var _victory_time:=0.
var _victory_fire:=false
var pulses
var _drone:=Vector3.ZERO
var _drone_time:=0.
var _current_cam:=-1
var _hud_clock:=0.
var _layout_changed:=false
var _sensor_zero:=Vector3.ZERO
var _sensor_angle:=Vector2.ZERO
var _pad_view:=Vector2.ZERO
var _pad_camera:=false
var _pad_id:=-1
var _pad_brake:=false
var _started_camera:=false
const FIELDS = ["side_camera","radio_on","rita_on","escort_save","purchases","hangar_id","thermal_guard","adaptive","show_chart","shadow_detail","detail_clouds","view_detail","foliage_detail","simulation","mission","campaign","region","wing","layout_slot","schemes","hud_scales","hud_opacity","gyro","pad_enabled","look_gain","sensor_gain","service","map_scale","show_state","range_mode","range_best","tuning","nav_points","weather","instruments","mix_values","course","course_bests","course_splits","contract","fulfilled","layout","badges_owned","callsign","badge","quality","fps_cap","show_fps","slalom","records_time","trial_wins","kind","handling","assist","invert","volume","read_notice","free_flight","xp","gold","runs","wins","best","total","practice_start"]
var phase := "menu"
var paused := false
const START_LABELS := ["Ангар 01","Северо-запад","Северо-восток","Юго-восток","Юго-запад","Полоса 02","Полоса 03"]
const SECTORS := [Vector2.ZERO,Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
var practice_start := 0
var gear_down := true
var flap_down := false
var sticks := Vector2.ZERO
var pedals := 0.
var looking := Vector2.ZERO
var camera_range := 25.
var _arcade_frame := 0.
var returning := false
var can_score := false
var missed := false
var show_look_tip := true
var map_visible := false
var kind := 0
var handling := 1.
var assist := true
var invert := false
var volume := .8
var read_notice := false
var free_flight := false
var xp := 0
var gold := 0
var runs := 0
var wins := 0
var best := 0
var total := 0.
var sound
var screen
var world
var player
var craft
var traffic
var camera:Camera3D
var hud
var clock := 0.
var score := 0
var reward := 0
var reason := ""
var lives := 3
var throttle := 0.
var altitude := 0.
var tag_cd := 0.
var flare_cd := 0.
var hint := ""
var warning := 0.
var nearest:Node3D
var taxi_time := 0.
var ground_drive=preload("res://airfield/ground_drive.gd").new()
var turnaround
var distance_mode := 0
var alert_time := 0.
var notice_time := 0.
var notice_text := ""

var sortie=preload("res://sortie/plan.gd").new()
var up:Dictionary={}
var plus=preload("res://next/panel.gd").new()
var options_v6:Dictionary={}
const SecondChance=preload("res://sortie/second_chance.gd")
var recovery

func _ready():
    if get_tree().has_meta(SecondChance.META):
        recovery=get_tree().get_meta(SecondChance.META)
        get_tree().remove_meta(SecondChance.META)
    var conf := ConfigFile.new()
    if preload("res://career/profiles.gd").read(conf)==OK:
        var saved=conf.get_value("tablet","preferences",{})
        if saved is Dictionary:options_v6=saved
        for k in FIELDS: set(k,conf.get_value("pilot",k,get(k)))
        records.read(conf)
        if not conf.has_section_key("pilot","simulation"):simulation=0
    sortie.restore(conf.get_value("sortie","profile",{}))
    region=clampi(region,0,4)
    mission=clampi(mission,-1,Catalog.MISSIONS.size()-1)
    simulation=clampi(simulation,0,2)
    wing=clampi(wing,0,3)
    career.setup(self)
    map_scale=clampi(map_scale,0,3)
    minimap=preload("res://systems/minimap.gd").new()
    performance.connect_android()
    Input.joy_connection_changed.connect(_controller_changed)
    _controller_changed()
    weather=clampi(weather,0,9)
    contract=clampi(contract,-1,9)
    course=clampi(course,0,5)
    if instruments.size()!=10:instruments=[true,false,false,false,false,false,false,false,false,false]
    # Slot 6 used to change every instrument to knots/feet. Never let a
    # stored unit preference switch on the new optional variometer.
    if not conf.has_section_key("pilot","metric_hud"):instruments[HUD.VARIO]=false
    if not conf.has_section_key("pilot","center_hud"):
        instruments[0]=true
    # Upgrade only the old untouched preset. A pilot who later hides
    # every extra readout can still keep that exact choice after restart.
    if not conf.has_section_key("pilot","flight_scales") and (
        not conf.has_section_key("pilot","instruments")
        or instruments==[true,false,false,false,false,false,false,false,false,false]):
        instruments=STANDARD_INSTRUMENTS.duplicate()
    if mix_values.size()!=8:mix_values=[1.,1.,1.,1.,1.,1.,1.,1.]
    callsign=callsign.strip_edges().left(14)
    if callsign.is_empty(): callsign="Сокол"
    badge=clampi(badge,0,5)
    quality=clampi(quality,0,3)
    if fps_cap not in Graphics.LIMITS:fps_cap=60
    if records_time.size()!=3:records_time=[0.,0.,0.]
    if not free_flight:slalom=false
    if not free_flight or slalom or range_mode:mission=-1
    plus.init(self,options_v6)
    records.award.connect(_award)
    records.figure.connect(_figure)
    apply_options()
    get_viewport().size_changed.connect(_resize_world)
    kind=clampi(kind,0,2)
    var valid:Array=[]
    for id in purchases:
        if id is int and id>=3 and id<Fleet.COUNT and id not in valid:valid.append(id)
    purchases=valid
    if hangar_id not in purchases or Fleet.slot(hangar_id)!=kind:hangar_id=-1
    practice_start=clampi(practice_start,0,START_LABELS.size()-1)
    save_state()
    sound=Mix.new()
    add_child(sound)
    audio_world=preload("res://sound/soundscape.gd").new()
    add_child(audio_world)
    audio_world.setup(self)
    configure_controls()
    _screen("")
    plus.emit("ready")
    if recovery:
        SecondChance.launch.call_deferred(self)
        return
    if get_tree().has_meta("fleet_return"):
        var id:int=get_tree().get_meta("fleet_return")
        get_tree().remove_meta("fleet_return")
        screen.open_shop(id)

func save_state()->Error:
    # Demo flights run in a temporary scene. Never persist its state.
    if demo_id>=0 or recovery:return OK
    AudioServer.set_bus_volume_db(0,linear_to_db(maxf(.00001,volume)))
    AudioServer.set_bus_mute(0,volume<.01)
    var conf := ConfigFile.new()
    for k in FIELDS: conf.set_value("pilot",k,get(k))
    conf.set_value("pilot","center_hud",true)
    conf.set_value("pilot","metric_hud",true)
    conf.set_value("pilot","flight_scales",true)
    if up.get("story") and up.story.training:up.story._records.write(conf)
    else:records.write(conf)
    conf.set_value("tablet","preferences",options_v6)
    conf.set_value("sortie","profile",sortie.data)
    var result:=preload("res://career/profiles.gd").write(conf)
    if result!=OK:push_warning("Не удалось сохранить профиль пилота")
    _persist_in=-1.
    return result

func _award(title:String,points:int,coins:int):
    if demo_id>=0 or recovery or up.get("story") and up.story.training:return
    xp+=points
    gold+=coins
    toast="%s   +%d XP   +%d G"%[title,points,coins]
    toast_left=3.
    _persist_in=1.
    sound.cue("score")

func _figure(title:String):
    if toast_left<1.6:
        toast=title
        toast_left=1.6

func _resize_world():
    if is_instance_valid(surface):
        surface.size=performance.target(self)
        if sortie.live:sortie.live.eyes.resize()

func apply_options():
    performance.apply(self)
    performance.sync(self,true)
    if _grade!=effective_quality:
        _grade=effective_quality
        RenderingServer.global_shader_parameter_set("flight_quality",float(effective_quality))
    if is_instance_valid(screen) and screen.has_method("update_quality"):screen.update_quality()
    if is_instance_valid(craft):craft.set_quality(effective_quality)
    if is_instance_valid(sparks):sparks.reduced=effective_quality==0 or (up.has("mobile") and up.mobile.prefs.get("reduced",false))
    if not is_instance_valid(surface):return
    _resize_world()
    performance.apply_world(self)
    print("[Display] ",Graphics.NAMES[effective_quality]," ",surface.size," cap=",Engine.max_fps," interpolation=",ProjectSettings.get_setting("physics/common/physics_interpolation"))

func activate_preview(value:bool):
    live_preview=value
    if phase=="menu":return
    if is_instance_valid(cabin) and distance_mode==2:
        cabin.active(not value)
        camera.near=.48 if value else .12
    performance.sync(self,true)

func switch_layout(index:int):
    schemes[layout_slot]=[layout.duplicate(true),hud_scales.duplicate(),hud_opacity.duplicate()]
    layout_slot=clampi(index,0,2)
    var entry=schemes.get(layout_slot,[{},{},{}])
    layout=entry[0].duplicate(true)
    hud_scales=entry[1].duplicate()
    hud_opacity=entry[2].duplicate()
    if is_instance_valid(hud):hud._layout()
    save_state()

func _controller_changed(_device:=-1,_connected:=false):
    var pads:=Input.get_connected_joypads()
    _pad_id=pads[0] if not pads.is_empty() else -1
    _pad_camera=false
    _pad_brake=false
    _pad_view=Vector2.ZERO

func calibrate():
    _sensor_zero=Input.get_gravity()
    if _sensor_zero.is_zero_approx():_sensor_zero=Input.get_accelerometer()
    _sensor_angle=Vector2.ZERO
    return not _sensor_zero.is_zero_approx() or not Input.get_gyroscope().is_zero_approx()

func _device_axis(dt:float)->Vector2:
    var command:=Vector2.ZERO
    if gyro:
        var rotation:=Input.get_gyroscope()
        var gravity:=Input.get_gravity()
        if gravity.is_zero_approx():gravity=Input.get_accelerometer()
        var delta:=gravity-_sensor_zero
        var lean:=(Vector2(delta.x,-delta.z)*.18).limit_length()
        _sensor_angle+=Vector2(rotation.z,-rotation.x)*dt*1.6
        _sensor_angle=_sensor_angle.lerp(lean,1.-exp(-dt*5.))
        command=(_sensor_angle*float(sensor_gain)*.01).limit_length()
    if _pad_id>=0 and pad_enabled:
        var axis:=Vector2(Input.get_joy_axis(_pad_id,JOY_AXIS_LEFT_X),Input.get_joy_axis(_pad_id,JOY_AXIS_LEFT_Y))
        if axis.length()>.12:command+=axis.normalized()*clampf((axis.length()-.12)/.88,0.,1.)
        var look_at_stick:=Vector2(Input.get_joy_axis(_pad_id,JOY_AXIS_RIGHT_X),Input.get_joy_axis(_pad_id,JOY_AXIS_RIGHT_Y))
        _pad_camera=look_at_stick.length()>.14
        _pad_view=Vector2(-look_at_stick.x*PI,look_at_stick.y*1.3)
        _pad_brake=Input.is_joy_button_pressed(_pad_id,JOY_BUTTON_B)
        throttle=clampf(throttle+dt*.65*(Input.get_joy_axis(_pad_id,JOY_AXIS_TRIGGER_RIGHT)-Input.get_joy_axis(_pad_id,JOY_AXIS_TRIGGER_LEFT)),0.,1.)
    else:
        _pad_camera=false
        _pad_brake=false
    return command

func _create_view():
    surface=SubViewport.new()
    surface.name="FlightSurface"
    surface.world_3d=World3D.new()
    surface.audio_listener_enable_3d=true
    surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS
    surface.handle_input_locally=false
    surface.gui_disable_input=true
    _resize_world()
    add_child(surface)
    flight_view=TextureRect.new()
    flight_view.texture=surface.get_texture()
    flight_view.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
    flight_view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
    flight_view.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(flight_view)
    flight_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _gate(index:int):
    sound.gate(index,trial.total)
    if index==1:_say("Время пошло")


func _screen(panel:String):
    if is_instance_valid(screen): screen.queue_free()
    screen=Screen.new()
    screen.game=self
    screen.panel=panel
    add_child(screen)

const HUD = preload("res://flight/hud.gd")
const Sparks = preload("res://flight/sparks.gd")
var sparks
var ground_map
var tag_target := -1
var cam_frame := Quaternion.IDENTITY
var last_air := false
var starting := false

func launch(with_escort:=false,continuing:=false):
    if starting:return
    if with_escort and (demo_id>=0 or not Fleet.jet(vehicle_id())):return
    if continuing and (not with_escort or not can_resume_leg() or vehicle_id()!=escort_save.craft):return
    loading_escort=with_escort
    starting=true
    sound.cue("start")
    await get_tree().process_frame
    await get_tree().process_frame
    var replacing:=is_instance_valid(world)
    _clear()
    if replacing:await get_tree().process_frame
    sound.airframe=vehicle_id()
    if with_escort:
        free_flight=true
        slalom=false
        range_mode=false
        mission=-1
        if continuing:
            region=escort_save.region
            weather=escort_save.weather
    if slalom:
        region=0
        mission=-1
    if range_mode and (not Fleet.bomber(vehicle_id()) or slalom or not free_flight):range_mode=false
    if mission>=0:
        region=Catalog.MISSIONS[mission][2]
        weather=Catalog.MISSIONS[mission][3]
        practice_start=0
        contract=-1
    sortie.begin(self)
    if recovery:sortie.active=recovery.active.duplicate(true)
    performance.reset_window()
    calibrate()
    configure_controls()
    condition.begin(kind)
    hidden_ui=false
    _current_cam=-1
    _arcade_frame=0.
    phase="taxi"
    gear_down=true
    flap_down=false
    sticks=Vector2.ZERO
    pedals=0.
    looking=Vector2.ZERO
    returning=false
    can_score=false
    missed=false
    map_visible=false
    camera_range=25.
    paused=false
    throttle=0.
    clock=0.
    score=0
    lives=3
    altitude=0.
    reason=""
    hint=""
    nearest=null
    reward=0
    distance_mode=0
    tag_target=-1
    tag_cd=0.
    flare_cd=0.
    warning=0.
    alert_time=10.
    notice_time=0.
    taxi_time=0.
    ground_drive.reset()
    last_air=false
    if not recovery:runs+=1
    trial_record=false
    toast_left=0.
    records.begin(kind)
    records._flight["airframe"]=vehicle_id()
    _create_view()
    world=Valley.instantiate()
    world.get_node("Terrain").region=region
    world.get_node("Forest").region=region
    ground_map=world.get_node("Terrain")
    if (not free_flight and sortie.current.is_empty()) or (recovery and recovery.combat):
        ground_map.outposts=true
        world.get_node("Forest").outposts=true
    if sortie.current.has("cells"):
        ground_map.edited_land=preload("res://sortie/district.gd").new()
        ground_map.edited_land.configure(sortie.current.cells)
    if range_mode:
        sortie.field=preload("res://sortie/frontier.gd").new()
        sortie.field.configure(ground_map,region)
        ground_map.frontier=sortie.field
        world.add_child(sortie.field)
    if with_escort:
        # Keep the weather material handles. Skip generating ~1.7 million
        # invisible valley triangles and the airfield's local forest.
        ground_map.streamed_route=true
        world.get_node("Forest").free()
    surface.add_child(world)
    if sortie.field:sortie.field.build()
    if not with_escort:world.add_child(Apron.new())
    region_world=preload("res://maps/regions.gd").new()
    world.add_child(region_world)
    if with_escort:
        region_world.set_process(false)
        region_world.strips.clear()
    else:region_world.setup(self)
    if ground_map.edited_land:ground_map.edited_land.populate(self)
    player=Pilot.new()
    player.airframe=vehicle_id()
    player.sample_ground=_ground
    world.add_child(player)
    player.reset_runway(kind)
    player.stability_assist=assist
    craft=Aircraft.new()
    player.add_child(craft)
    craft.setup(vehicle_id())
    if not range_mode:craft.show_slots()
    if craft.wing:craft.wing.load_plan(vehicle_id(),sortie.active)
    if vehicle_id()<3 or Fleet.flanker(vehicle_id()):career.decorate(self,craft)
    camera=Camera3D.new()
    camera.near=.48
    camera.far=64000
    camera.fov=61
    world.add_child(camera)
    camera.make_current()
    pace=preload("res://scenery/velocity/pace.gd").new()
    flight_view.add_child(pace)
    pace.setup(self)
    apply_options()
    preload("res://sortie/finish.gd").paint(self,craft)
    cabin=preload("res://cockpit/cabin.gd").new()
    camera.add_child(cabin)
    cabin.setup(self)
    if not free_flight:
        traffic=Airspace.new()
        world.add_child(traffic)
        traffic.setup(ground_map,_bot,-1,true)
        traffic.configure(self)
        focus_ring=preload("res://systems/focus.gd").new()
        focus_ring.setup(traffic.bots.size())
        air_effects=preload("res://systems/air_effects.gd").new()
        world.add_child(air_effects)
        air_effects.setup(self)
    sparks=Sparks.new()
    sparks.reduced=effective_quality==0 or (up.has("mobile") and up.mobile.prefs.get("reduced",false))
    sparks.dark=weather==3
    world.add_child(sparks)
    if not free_flight:
        comet_view=preload("res://fleet/controls/comet_view.gd").new()
        world.add_child(comet_view)
        comet_view.plumes=sparks.plumes
        comet_view.setup(player.is_rotor(),Stores.resolve(vehicle_id(),sortie.active),Stores.second(vehicle_id(),sortie.active))
    hud=HUD.new()
    hud.game=self
    add_child(hud)
    var overlay:=preload("res://flight/overlay.gd").new()
    overlay.game=self
    hud.add_child(overlay)
    if with_escort:
        escort=preload("res://missions/airbridge/escort.gd").new()
        world.add_child(escort)
        escort.setup(self,continuing)
        hud._layout()
    elif free_flight and slalom:
        trial=TimeTrial.new()
        world.add_child(trial)
        trial.setup(ground_map,course)
        trial.set_pace(kind,course_times()[kind],course_splits.get("%d/%d"%[course,kind],[]))
        trial.cleared.connect(_gate)
        player.air_start(kind,trial.start_pos,trial.bearing)
        player.stability_assist=assist
        gear_down=player._fixed_gear
        last_air=true
        throttle=.47
        altitude=trial.start_pos.y-_ground(trial.start_pos)
        phase="flight"
        _say("Таймер запустится в первых воротах")
    elif free_flight and practice_start>=5:
        var site:Vector2=Registry.EXTRA[practice_start-5]
        player.position=Vector3(site.x,.12,site.y+1348.)
        phase="runway"
        _say("Аэродром   /   "+Registry.FIELDS[region][practice_start-5])
    elif free_flight and practice_start>0:
        var sector:Vector2=SECTORS[practice_start]
        var at:=Vector3(sector.x*10000.,0.,sector.y*10000.)
        at.y=maxf(3950.,_ground(at)+1500.)
        player.air_start(kind,at,atan2(-sector.x,sector.y))
        player.stability_assist=assist
        gear_down=player._fixed_gear
        player.gear=float(gear_down)
        player.flap=0.
        last_air=true
        throttle=.72
        altitude=at.y-_ground(at)
        phase="flight"
        _say("Тренировка   /   "+START_LABELS[practice_start])
    elif player.is_rotor():
        player.position=Vector3(520.,.12,820. if vehicle_id()==3 else 890.)
        phase="runway"
    else:
        _taxi(0.)
    if player.is_rotor():
        player.rotor.manual=not assist or bool(profile()[8])
        player.rotor.independent_pedals=bool(profile()[9])
        gear_down=true
        flap_down=false
        player.flap=0.
        player.gear=1.
        throttle=.5 if player.airborne else 0.
    if demo_id>=0:_say(("Пробный вылет" if free_flight else "Пробный бой")+"   /   "+vehicle_name()+"   ·   без наград")
    if mission>=0 and free_flight and not slalom:
        director=preload("res://missions/director.gd").new()
        world.add_child(director)
        director.setup(self)
    elif not escort and free_flight and not slalom and not range_mode and contract>=0:
        expedition=Expedition.new()
        expedition.start(self)
    if not escort and free_flight and not slalom and wing>0 and not director and not range_mode:
        formation=preload("res://traffic/wing.gd").new()
        world.add_child(formation)
        formation.setup(self)
    dynamics=preload("res://physics/dynamics.gd").new()
    world.add_child(dynamics)
    dynamics.setup(self)
    if continuing:dynamics.fuel=clampf(escort_save.fuel,0.,1.)
    nav=preload("res://flight/navigation.gd").new()
    nav.begin(self)
    climate=preload("res://weather/scenarios.gd").new()
    world.add_child(climate)
    climate.setup(self)
    scenery=preload("res://scenery/ambience.gd").new()
    world.add_child(scenery)
    scenery.setup(self)
    pulses=preload("res://systems/pulse.gd").new()
    world.add_child(pulses)
    pulses.setup(self)
    if traffic:
        rivals=preload("res://systems/rival_play.gd").new()
        rivals.setup(self)
    if range_mode:
        arena=preload("res://systems/arena.gd").new()
        world.add_child(arena)
        arena.setup(self)
    elif traffic and ground_map.outposts:
        sector=preload("res://sortie/sector.gd").new()
        world.add_child(sector)
        sector.setup(self)
    _mechanisms(0.,Vector2.ZERO,0.)
    _follow(1.)
    hud.draw.connect(plus_draw)
    plus.emit("start")
    sortie.live=preload("res://sortie/live.gd").new()
    world.add_child(sortie.live)
    sortie.live.setup(self,continuing)
    if traffic and craft.wing and up.has("world") and is_instance_valid(up.world.ops):
        turnaround=preload("res://airfield/turnaround.gd").new()
        world.add_child(turnaround)
        turnaround.build(up.world.ops)
        turnaround.prepare(craft.wing)
    if recovery:SecondChance.restore(self)
    recorder.begin(self)
    sortie.live.samples.tick(self)
    radio=preload("res://sound/radio.gd").new()
    world.add_child(radio)
    radio.setup(self)
    world.reset_physics_interpolation()
    if not with_escort:region_world._stream(Vector2(camera.position.x,camera.position.z))
    # Pre-render the first frame while the input is locked. No flight time
    # should be lost to first-use driver compilation.
    if DisplayServer.get_name()!="headless":
        if arena:arena.prime(true)
        if sector:sector.prime(true)
        if not escort:pulses.prime(true)
        await RenderingServer.frame_post_draw
        if not is_instance_valid(world):
            starting=false
            return
        if arena:arena.prime(false)
        if sector:sector.prime(false)
        if not escort:pulses.prime(false)
    starting=false
    save_state()
    print("[Flight] ",vehicle_name(),"  bots=",0 if free_flight else traffic.bots.size(),"  start=",player.position)

func _bot(k:int) -> Node3D:
    var model:=Aircraft.new()
    model.setup(k,true)
    return model

func plus_draw():
    if is_instance_valid(hud) and not paused and phase in ["flight","runway","taxi"]:plus.emit("draw",hud)

func _clear():
    plus.close_panel()
    if sortie.live:sortie.live.eyes.finish()
    if is_instance_valid(world):
        plus.emit("stop")
        world.process_mode=Node.PROCESS_MODE_DISABLED
    if radio:radio.stop()
    radio=null
    if audio_world:audio_world.reset()
    if is_instance_valid(screen): screen.queue_free()
    screen=null
    if is_instance_valid(hud):
        hud.hide()
        hud.clear_input()
        hud.queue_free()
    hud=null
    sound.fly_by(null,null)
    if is_instance_valid(flight_view):flight_view.queue_free()
    if is_instance_valid(surface):surface.queue_free()
    sortie.live=null
    sortie.field=null
    pace=null
    flight_view=null
    surface=null
    trial=null
    escort=null
    live_preview=false
    formation=null
    cabin=null
    director=null
    scenery=null
    dynamics=null
    arena=null
    sector=null
    air_effects=null
    rivals=null
    _victory_time=0.
    _victory_fire=false
    observer=null
    pulses=null
    region_world=null
    recorder.ring.clear()
    climate=null
    nav=null
    expedition=null
    world=null
    camera=null
    sparks=null
    turnaround=null
    comet_view=null
    focus_ring=null
    player=null
    craft=null
    nearest=null
    traffic=null
    ground_map=null

func to_menu():
    if recovery:
        if starting:return
        starting=true
        get_tree().call_deferred("reload_current_scene")
        return
    if demo_id>=0:
        if starting:return
        starting=true
        var tree:=get_tree()
        tree.set_meta("fleet_return",demo_id)
        # Re-read the original pilot, mode and wallet on the next frame.
        tree.call_deferred("reload_current_scene")
        return
    if phase not in ["end","menu"]:
        plus.emit("abort")
        _credit(false)
    _clear()
    phase="menu"
    paused=false
    performance.sync(self,true)
    _screen("")
    save_state()

func resume():
    if not paused: return
    if up.has("aero") and up.aero.training:up.aero.instructor.review=false
    paused=false
    performance.reset_window()
    performance.sync(self,true)
    if player.is_rotor() and player.stability_assist!=assist:player.rotor.manual=not assist
    player.stability_assist=assist
    map_visible=false
    screen.hide()
    screen.queue_free()
    screen=null
    hud.clear_input(true)

func _credit(win:bool):
    if demo_id>=0 or recovery:return
    if up.has("mobile") and up.mobile.benchmark:return
    if up.has("aero") and up.aero.training:
        reward=0
        save_state()
        return
    if up.get("story") and up.story.training:return
    preload("res://sortie/service_history.gd").commit(self)
    sortie.award_research(self,win)
    preload("res://sortie/scenario.gd").record(self,win)
    records.finish(score,win)
    career.finish(self,win)
    if escort:
        reward=500 if win else 0
        if win:
            gold+=reward
            xp+=200
            career._entry("Сопровождение Boeing",reward)
        total+=clock
        save_state()
        return
    if director:
        reward=director.gold if win else 0
        if win:
            gold+=reward
            xp+=director.xp
        total+=clock
        save_state()
        return
    if not sortie.current.is_empty():
        var story:bool=sortie.current.has("series")
        reward=(175 if story else 85)+score*10 if win else 0
        if win:
            wins+=1
            gold+=reward
            xp+=(85 if story else 40)+score*4
            career._entry(sortie.current.get("title","Мой вылет"),reward)
        total+=clock
        save_state()
        return
    if arena:
        range_best=maxi(range_best,score)
        reward=score*10+(45 if win else 0)
        gold+=reward
        xp+=score*5+(20 if win else 0)
        total+=clock
        save_state()
        return
    if trial:
        if win:
            trial_wins+=1
            var times=course_times()
            trial_record=times[kind]<=0 or trial.elapsed<times[kind]
            if trial_record:
                times[kind]=trial.elapsed
                course_splits["%d/%d"%[course,kind]]=trial.splits.duplicate()
            xp+=50
            reward=125
        else: reward=0
        total+=clock
        gold+=reward
        save_state()
        return
    reward=score*20+(50 if win else 0)
    total+=clock
    gold+=reward
    best=maxi(best,score)
    xp+=score*10+(20 if win else 0)
    if win: wins+=1
    save_state()

var observer

func _finish(message:String,win:=false,killer:Node3D=null):
    if phase=="end": return
    recorder.tick(self,0.)
    phase="end"
    if sortie.live:
        sortie.live.crew.stop()
        var book=sortie.live.logbook
        book.add(message,book.BATTLE if win else book.LOSS,-1,Vector3.ZERO,-1,0 if win else maxi(book.last_loss,book.last_hit))
    sound.fly_by(null,null)
    reason=message
    if not recovery:plus.emit("end",win)
    _credit(win)
    hud.clear_input()
    if air_effects and win and (traffic.has_hot_wreck() or (sector and sector._win_time>0.)):
        # Credit immediately, including custom rounds with a smaller goal.
        _victory_fire=true
        live_preview=true
        performance.sync(self,true)
        _victory_time=sector._win_time if sector and sector._win_time>0. else 1.15
        hud.queue_redraw()
        return
    hud.hide()
    var manual:bool=sortie.live!=null and sortie.live.escape.requested
    if manual and not air_effects:
        air_effects=preload("res://systems/air_effects.gd").new()
        world.add_child(air_effects)
        air_effects.setup(self)
    if not win and air_effects and (manual or lives<=0 or player.crashed or is_instance_valid(killer)):
        observer=preload("res://flight/observer.gd").new()
        observer.game=self
        screen=observer
        add_child(observer)
        observer.begin(killer)
        return
    sound.cue("score" if win else "crash")
    _screen("end")

func _taxi(dt:float):
    # Constant middle speed and continuous quarter turn onto runway 36.
    taxi_time+=dt
    var path_length:=189.+PI*.5*32.
    var p:=minf(taxi_time/16.,1.)
    var dist:=path_length*(.5-.5*cos(PI*p))
    var a:=maxf(dist-189.,0.)/32.
    player.position=Vector3(221.-dist,.12,1380.) if dist<189. else Vector3(32.-32.*sin(a),.12,1348.+32.*cos(a))
    player.rotation=Vector3(0,PI*.5-a,0)
    player.speed=path_length*PI/32.*sin(PI*p)
    player.engine=.18+sin(PI*p)*.15
    if p>=1.:
        player.reset_runway(kind)
        if sortie.live:player._profile=sortie.live.health.tuned
        player.position.z=1348.
        phase="runway"
        hud.clear_input()
        sound.cue("select")
        print("[Flight] Manual control ",player.position)

func _ground(p:Vector3) -> float:
    if escort:return escort.floor_at(p)
    if sortie.current.get("deck",false) and preload("res://sortie/carrier.gd").on_deck(p):return preload("res://sortie/carrier.gd").PLAN.y
    if absf(p.x)<=32.5 and absf(p.z)<=1530.: return .12
    if is_instance_valid(region_world) and region_world.has_method("is_apron") and region_world.is_apron(p):return .12
    if is_instance_valid(region_world) and region_world.on_strip(p):return .12
    return maxf(-12.,ground_map.ground_height(p.x,p.z))

func _follow(dt:float,look_dt:float=-1.):
    # Transport the entire orientation through vertical and inverted flight.
    # No reconstruction from ambiguous heading/roll at the poles.
    var desired:Quaternion=player.basis.get_rotation_quaternion()
    cam_frame=cam_frame.slerp(desired,1.-exp(-dt*1100./controls.profile[6])).normalized()
    # Camera idle time follows unpaused input time, even in a slow lesson.
    hud.advance_look(dt if look_dt<0. else look_dt)
    var target:Vector2=hud.look
    if sortie.live:target=sortie.live.eyes.look(dt,target)
    if _pad_camera and not hud.looking:target=_pad_view
    if Input.is_key_pressed(KEY_V): target=Vector2(PI,0.)
    if sortie.live:target=sortie.live.checklist.glance(target)
    # Positive screen Y means look down. Smooth in camera space rather
    # than applying the pitch inversion selected for the flight controls.
    looking=looking.lerp(target,1.-exp(-dt*(25. if hud.looking else 7.5)))
    if hud.looking and looking.length()>.12: show_look_tip=false
    var switched:=_current_cam!=distance_mode
    if switched:
        _current_cam=distance_mode
        cabin.active(distance_mode==2)
        camera.near=.12 if distance_mode==2 else .48
        if distance_mode==2:camera.fov=70.
    if distance_mode==2:
        camera.position=player.position+player.basis*cabin.eye()
        camera.basis=player.basis*Basis(Vector3.UP,looking.x)*Basis(Vector3.RIGHT,clampf(-looking.y-.14,-1.53,1.53))
        cabin.tick(dt)
        if switched:camera.reset_physics_interpolation()
        return
    if distance_mode in [3,4]:
        var gap:=_drone.distance_to(player.position)
        var jump:=switched or gap>940. or gap<14. or _drone_time<=0.
        if jump:
            _drone_time=6.
            _drone=player.position+player.velocity.limit_length(280.)*1.8+Vector3(35.,0,16.)
            _drone.y=_ground(_drone)+4.
        _drone_time-=dt
        # Raise the orbit eye to look down. A negative displacement used to
        # place it under the plane when swiping down in the fly-around view.
        var flyby:=Basis(Vector3.UP,clock*.27+looking.x)
        var circle:=Vector3(24.,0.,19.)
        var angle:=clampf(atan2(6.,circle.length())+looking.y,-1.47,1.50)
        var radius:=sqrt(circle.length_squared()+36.)
        var arm:=circle.normalized()*(radius*cos(angle))+Vector3.UP*(2.+radius*sin(angle))
        camera.position=_drone if distance_mode==3 else player.position+flyby*arm
        camera.position.y=maxf(camera.position.y,_ground(camera.position)+1.4)
        var aim:Vector3=player.position+Vector3.UP*2.
        if camera.position.distance_to(aim)>.1:
            camera.look_at(aim,Vector3.UP if absf((aim-camera.position).normalized().y)<.999 else Vector3.RIGHT)
        if distance_mode==3 and looking.length_squared()>.000001:
            # Pan relative to the tracking camera's screen. Keep a little
            # of the plane in view when the long lens is zoomed in.
            var gain:=clampf(camera.fov/64.,.065,1.)
            camera.basis=camera.basis*Basis(Vector3.UP,looking.x*gain)*Basis(Vector3.RIGHT,-looking.y*gain)
        camera.fov=clampf(1500./maxf(camera.position.distance_to(aim),1.),4.,63.) if distance_mode==3 else 46.
        if switched or (jump and distance_mode==3):camera.reset_physics_interpolation()
        if sortie.live:sortie.live.checklist.camera()
        return
    var b:=Basis(cam_frame)
    var d:=1. if kind!=2 else .75
    if vehicle_id()>=3:d=clampf(float(Fleet.SPAN[vehicle_id()])*.061,.57,1.15)
    camera_range=lerpf(camera_range,25. if distance_mode==0 else 39.,1.-exp(-dt*6.))
    var mix:=inverse_lerp(25.,39.,camera_range)
    var center:Vector3=player.position+b.y*lerpf(3.55,5.55,mix)*d
    var pan:=b*Basis(Vector3.UP,looking.x)
    var offset:=Vector3(0,lerpf(3.85,5.45,mix),camera_range)*d
    if is_instance_valid(pace) and Fleet.jet(vehicle_id()) and not range_mode:
        # Chase camera displacement only. Do not bend the horizon or change
        # the simulated speed to exaggerate the low-altitude ground rush.
        offset.z+=pace._drag*(1.-mix*.4)
        offset.y-=pace._skim*1.12
        center.y-=pace._skim*.44
    if turnaround and turnaround.view>0. and distance_mode==0 and not hud._option6("reduced",false):
        var t:=smoothstep(0.,1.,turnaround.view)
        pan=pan*Basis(Vector3.UP,.49*t)
        center+=b.z*(5.6*t)
        offset.y+=8.7*t
        offset.z-=2.2*t
    if player.is_rotor() and distance_mode==0:
        # A three-quarter view on the pad eases back to centre with motion.
        var still:=1.-smoothstep(1.,16.,player.velocity.length())
        offset.x+=still*7.5
        offset.y+=2.6+still*2.8
        center.y-=.53
    # Frame the arcade preview above the silhouette in the close chase view.
    # Ease in after takeoff. Ignore terrain fluctuations and effect triggers.
    if range_mode:
        _arcade_frame=move_toward(_arcade_frame,float(phase=="flight"),dt)
        var framing:float=(1.-clampf(mix,0.,1.))*smoothstep(0.,1.,_arcade_frame)*d
        center+=b.y*4.4*framing
        offset.y+=7.8*framing
    # Limit the total elevation including the chase arm's existing offset.
    # Otherwise a long down swipe can cross the pole and reverse the view.
    var base_elevation:=atan2(offset.y,offset.z)
    var elevation:=clampf(base_elevation+looking.y,-1.51,1.51)
    if arena and player.airborne:
        var tilt:=.0
        if arena.preview_point.is_finite() and looking.length()<.075 and absf(player.roll)<.79:
            var ahead:Vector3=b.inverse()*(arena.preview_point-player.position)
            if ahead.z< -40.:
                tilt=clampf(atan2(-ahead.y,-ahead.z)+.244-base_elevation,0.,1.05)
        arena.look_down=lerpf(arena.look_down,tilt,1.-exp(-dt*(3.6 if tilt>0. else 7.)))
        elevation=clampf(elevation+arena.look_down*(1.-smoothstep(.06,.32,looking.length())),-1.51,1.51)
    var orbit:=pan*Basis(Vector3.RIGHT,base_elevation-elevation)
    var pos:Vector3=center+orbit*offset
    if phase!="taxi":
        pos.y=maxf(pos.y,_ground(pos)+1.55)
        # When looking around on the ground, keep the camera in front of nearby walls.
        if altitude<65. and absf(player.position.x)<580. and absf(player.position.z)<1800.:
            var hit:Dictionary=world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(center,pos))
            if not hit.is_empty():
                pos=hit.position+(center-pos).normalized()*.7
    camera.position=pos
    var dir:Vector3=center-pos
    if dir.length_squared()>.0001:
        camera.look_at(center,orbit.y if absf(dir.normalized().dot(orbit.y))<.998 else orbit.x)
    if switched:camera.reset_physics_interpolation()
    if is_instance_valid(pace):pace.chase(dt)
    else:camera.fov=lerpf(camera.fov,float(controls.profile[7])+minf(player.speed*.039,12.),1.-exp(-dt*3.))

    if sortie.live:sortie.live.checklist.camera()

func _mechanisms(dt:float,stick:Vector2,rudder:float):
    sticks=sticks.lerp(stick.limit_length(),1.-exp(-dt*14.))
    pedals=lerpf(pedals,clampf(rudder,-1.,1.),1.-exp(-dt*11.))
    if player.is_rotor():
        gear_down=true
        flap_down=false
    if sortie.live:
        sortie.live.health.move_parts(dt)
    else:
        player.gear=move_toward(player.gear,float(gear_down),dt/2.2)
        player.flap=move_toward(player.flap,float(flap_down),dt/1.35)
    craft.controls(sticks,pedals,player.flap,player.gear)
    var wheel_speed:float=player.speed
    if player.is_rotor() or player.velocity.dot(-player.basis.z)<-.01:
        wheel_speed=player.velocity.dot(-player.basis.z)
    craft.wheel_step(dt,wheel_speed,player.airborne,player.gear)

func _edge(dt:float):
    if escort:return
    var p:Vector3=player.position
    var extent:=maxf(absf(p.x),absf(p.z))
    var half:float=sortie.field.HALF if sortie.field else Registry.HALF
    if extent<half-500.:
        returning=false
        return
    if not player.airborne: return
    if extent>=half: returning=true
    if not returning: return
    # Across the map border there is only decorative scenery. Turn back into
    # play smoothly and retain the current run instead of ending or teleporting.
    var v:Vector3=player.velocity
    if v.x*v.x+v.z*v.z<.1: return
    var target:=atan2(-p.x,p.z)
    var err:=angle_difference(atan2(v.x,-v.z),target)
    var speed_limit:=dt*1.05
    player.turn_course(clampf(err,-speed_limit,speed_limit))

func _physics_process(dt):
    if observer:
        if not paused and not starting:observer.tick(dt)
        return
    if _victory_fire and phase=="end":
        if paused or starting or not is_instance_valid(traffic):return
        if _victory_time<=0. and is_instance_valid(screen) and is_instance_valid(screen.editor):return
        # The result remains immediately actionable. The last wreck still
        # reaches terrain behind it. Never re-enter scoring or weapon logic.
        if not live_preview:activate_preview(true)
        traffic.tick(dt,player.position,player.velocity)
        air_effects.tick(dt)
        if sector and sector._win_time>0.:sector.after_win(dt)
        if _victory_time>0.:
            _victory_time=maxf(0.,_victory_time-dt)
            if _victory_time<=0.:
                hud.hide()
                sound.cue("score")
                _screen("end")
        if _victory_time<=0. and not traffic.has_hot_wreck():
            _victory_fire=false
            activate_preview(false)
        return
    if starting or paused or phase in ["menu","end"]: return
    if sortie.live and sortie.live.crew.step<3:
        sortie.live.crew.warm_up(dt)
        return
    if up.has("races") and up.races.hold(dt):return
    if up.has("aero") and up.aero.training and up.aero.instructor.hold(up.aero):return
    var look_dt:float=dt
    if up.has("aero") and up.aero.slow:dt*=0.45
    plus.emit("before",dt)
    if phase=="taxi":
        _taxi(dt)
        _mechanisms(dt,Vector2.ZERO,0.)
    else:
        var command:Vector2=hud.stick+Vector2(float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)),float(Input.is_key_pressed(KEY_DOWN))-float(Input.is_key_pressed(KEY_UP)))
        command+=_device_axis(dt)
        if invert: command.y*=-1
        var turn:float=hud.rudder+float(Input.is_key_pressed(KEY_E))-float(Input.is_key_pressed(KEY_Q))
        if pad_enabled and _pad_id>=0:turn+=float(Input.is_joy_button_pressed(_pad_id,JOY_BUTTON_RIGHT_SHOULDER))-float(Input.is_joy_button_pressed(_pad_id,JOY_BUTTON_LEFT_SHOULDER))
        throttle=clampf(throttle+dt*.62*(float(Input.is_key_pressed(KEY_W))-float(Input.is_key_pressed(KEY_S))),0.,1.)
        var before:Vector3=player.position
        # Keep full stick travel available even at low sensitivity.
        command=controls.stick(command,handling,dt)
        if sortie.live:
            sortie.live.crew.before(dt)
            command=sortie.live.rig.steer(dt,command)*sortie.live.crew._power
            turn*=sortie.live.crew._power
            command=sortie.live.health.hydraulics(dt,command)
            turn*=.33+.0067*sortie.live.health.parts[1]
        turn=controls.pedals(turn)
        _mechanisms(dt,command,turn)
        dynamics.before(dt)
        if sortie.live:sortie.live.health.before()
        var braking:bool=hud.brake or _pad_brake or Input.is_key_pressed(KEY_B)
        if ground_drive.active and player.airborne:ground_drive.reset()
        if ground_drive.active:
            ground_drive.step(self,dt,command,turn,braking)
        elif not escort or not escort.guide(dt,command,turn,braking):
            if not sortie.live or not sortie.live.rig.drive_step(dt,command,turn,braking):
                player.tick(dt,command,turn,throttle,braking,_ground(before))
        dynamics.after(dt)
        if radio and rita_on:radio.rita.motion(player,dt)
        condition.tick(self,dt)
        if sortie.live:
            sortie.live.crew.tick(dt)
            sortie.live.health.tick(dt)
        altitude=maxf(0.,player.position.y-_ground(player.position))
        var contact:bool=_hit_structure(before)
        if ground_drive.active and contact:
            player.position=before
            player.velocity=Vector3.ZERO
            player.speed=0.
            ground_drive.signed_speed=0.
            throttle=0.
            _say("Нет проезда   ·   смени направление")
        elif player.crashed or contact:
            _finish("Вертолёт потерян" if player.is_rotor() else "Самолёт потерян")
            return
        if player.skidding and not player.gear_failure and player.speed<.5:
            gear_down=true
            throttle=0.
        if player.brushed:
            _say("Касание  ·  выпусти шасси" if player.gear<.98 else "Касание  ·  снизь скорость")
        elif player.airborne and not gear_down and not player._fixed_gear and altitude<70. and player.velocity.y< -1. and notice_time<=0.:
            _say("Для посадки выпусти шасси")
        _edge(dt)
        if sortie.field:sortie.field.stream(player.position)
        if not (up.has("aero") and up.aero.training or up.has("mobile") and up.mobile.benchmark):records.tick(player,altitude,dt)
        if not player.is_rotor() and (not sortie.live or sortie.active.realism<2):controls.assist(self)
        if expedition and not expedition.won:
            expedition.tick(self,dt)
            if expedition.won:
                var details=Expedition.LIST[contract]
                if not contract in fulfilled:
                    fulfilled.append(contract)
                    _award(details[0],details[2],details[3])
                    save_state()
                else:
                    _figure("Выполнено   /   "+details[0])
        if player.airborne:
            clock+=dt
            phase="flight"
            if not last_air: sound.cue("liftoff")
        elif last_air:
            phase="runway"
            var landing:String="На фюзеляже  ·  дождись остановки" if player.skidding else dynamics.landing_message()
            if pulses and not escort and _at_base(player.position):
                var used:bool=pulses.stock.remaining<pulses.stock.capacity
                pulses.stock.refill()
                if used:landing+="  ·  Патроны пополнены"
            _say(landing)
        last_air=player.airborne

    if sortie.live:sortie.live.step(dt)
    if phase=="end":return
    if turnaround:turnaround.tick(self,dt)
    sound.monitor(player,dt,altitude)
    craft.ground_pose(player.speed,player.airborne,player.pitch)
    if traffic:
        traffic.tick(dt,player.position,player.velocity)
        _closest()
        sound.fly_by(nearest,camera)
        if phase!="taxi": _round(dt)
    if trial and player.airborne:
        trial.tick(dt,player)
        if trial.done:
            _finish("Горный слалом пройден",true)
            return
    if escort:escort.advance(dt)
    if phase=="end":return
    _follow(dt,look_dt)
    if comet_view:comet_view.camera_tick(self)
    if rivals:rivals.shake()
    if sortie.live:sortie.live.eyes.step()
    if pulses and not escort:
        var combo:bool="pulse" in hud._held.values() or Input.is_key_pressed(KEY_R)
        if pad_enabled and _pad_id>=0:combo=combo or Input.is_joy_button_pressed(_pad_id,JOY_BUTTON_LEFT_STICK)
        pulses.tick(dt,combo and phase=="flight" and (not sortie.live or sortie.live.crew.unconscious<=0.))
        if phase=="end":return
    if air_effects:air_effects.tick(dt)
    if scenery:scenery.tick(dt)
    if formation:formation.tick(dt)
    if director and phase in ["flight","runway"]:
        director.tick(dt)
        if phase=="end":return
    if sector:
        sector.tick(dt)
        if phase=="end":return
    if arena:
        arena.tick(dt)
        if phase=="end":return
    plus.emit("step",dt)
    if phase=="end":return
    recorder.tick(self,dt)
    if sortie.live:sortie.live.samples.tick(self)
    if not escort and nav and phase in ["flight","runway"]:nav.tick(self,dt)
    toast_left-=dt
    if _persist_in>=0.:
        _persist_in-=dt
        if _persist_in<=0.:save_state()
    _tips(dt)

func _at_base(where:Vector3)->bool:
    # Contact physics treats the deck as a flat strip, but the fixed ground
    # service vehicles and taxi controller only operate at land airfields.
    if player.deck_mode and preload("res://sortie/carrier.gd").on_deck(where):return false
    if player.strip_index(where)>=0 or condition.standing_at(where):return true
    if region_world and not escort and region_world.is_apron(where):return true
    if not player.is_rotor():return false
    return Vector2(where.x-520.,minf(absf(where.z-820.),absf(where.z-890.))).length_squared()<=20.*20.

var _ground_ray:=PhysicsRayQueryParameters3D.new()
func _hit_structure(before:Vector3) -> bool:
    if ground_map and ground_map.get("edited_land") and ground_map.edited_land.contact(before,player.position):return true
    if escort:
        var p:Vector3=player.position
        return escort.land.in_building(p.x,p.y,escort.origin-p.z)
    if region_world and region_world.hit_structure(before,player.position):return true
    if before.y>95 or absf(before.z)>1700 or before.x<42 or before.x>600: return false
    var offset:Vector3=player.basis*Vector3(0,1.9,-3.)
    if before==player.position:return false
    _ground_ray.from=before+offset
    _ground_ray.to=player.position+offset
    return not world.get_world_3d().direct_space_state.intersect_ray(_ground_ray).is_empty()

func _closest():
    var dist:=3000.*3000.
    nearest=null
    for other in traffic.bots:
        if not other.visible or other.get_meta("round_hp",3)<=0 or other.get_meta("team",1)==0:continue
        var ds:float=player.position.distance_squared_to(other.position)
        if ds<=dist:
            nearest=other
            dist=ds
    can_score=_seen_by(player,nearest)

func _seen_by(actor:Node3D,other:Node3D) -> bool:
    # A purely arcade scoring gate, independent of the spectator camera.
    if not is_instance_valid(other) or not other.visible: return false
    var origin:=actor.position+actor.basis.y*1.8
    var destination:=other.position+other.basis.y*1.8
    var local:=actor.basis.transposed()*(destination-origin)
    if local.z>=0 or absf(local.x)>-local.z or absf(local.y)>-local.z*.72: return false
    return clear_view(origin,destination)

func clear_view(origin:Vector3,destination:Vector3)->bool:
    if ground_map and not preload("res://sortie/awareness.gd").surface_open(ground_map,origin,destination):return false
    _visibility_ray.from=origin
    _visibility_ray.to=destination
    return world.get_world_3d().direct_space_state.intersect_ray(_visibility_ray).is_empty()

func bot_out(bot:Node3D):
    if not traffic or not is_instance_valid(bot) or phase!="flight" or paused:return
    var i:int=traffic.bots.find(bot)
    if i<0 or not traffic.retire(i):return
    if sortie.live:
        var enemy=traffic._pilots[i]
        if enemy.last_hit==0 or enemy.node.get_meta("round_health",100)>0 or tag_target==i:
            var wing:float=Fleet.SPAN[int(bot.get_meta("vehicle_id",0))]*.205
            traffic.strike(bot,bot.to_global(Vector3(wing*enemy.hand,2.1,.3)),true)
        var ledger=sortie.live.logbook
        ledger.add("Сбит · "+traffic.callsign(bot),ledger.BATTLE,enemy.spar.last,enemy.spar.last_local,i,enemy.last_hit)
    air_effects.boom(bot,i)
    sparks.end=bot.position
    sparks.glint=.55
    if tag_target==i:
        tag_target=-1
        sparks.miss()
        sparks.sweep=0.
    if sparks.opponent==bot:
        sparks.break_reply()
        warning=0.
        alert_time=randf_range(7.,13.)
    if focus_ring:focus_ring.leave(traffic,i)
    score+=1
    _closest()
    sound.fly_by(nearest,camera)
    _say("Соперник сбит  +1" if demo_id>=0 else "Соперник сбит  +1     /     +20 G")
    if score>=int(sortie.current.get("goal",5)):
        air_effects.tick(0.)
        _finish("Победа   /   "+Registry.NAMES[region],true)

func _round(dt:float):
    focus_ring.tick(self,dt)
    rivals.tick(dt)
    if phase=="end":return
    tag_cd=maxf(tag_cd-dt,0.)
    if comet_view:
        comet_view.advance(dt,focus_ring,self)
        if phase=="end":return
        if player.is_rotor() and phase=="flight" and sortie.live.crew.unconscious<=0. and (comet_view._keyboard or "tag" in hud._held.values()):
            _series_tap()
    flare_cd=maxf(flare_cd-dt,0.)
    if tag_target>=0 and not missed and focus_ring.broken(self,dt):
        missed=true
        sparks.miss()
    sparks.reply_actor=focus_ring.reply_actor
    sparks.reply_silver=Stores.radio(focus_ring.fired_key)
    sparks.reply_flash=focus_ring.flash
    var echo_lost:bool=warning>0. and sortie.live and sortie.live.sensors.bent(dt)
    if warning>0 and (not player.airborne or not is_instance_valid(sparks.opponent) or not _seen_by(sparks.opponent,player) or echo_lost):
        if echo_lost and sortie.live._warned:_say("РЛ   ·   Срыв сопровождения у земли")
        sparks.break_reply()
        warning=0.
        alert_time=randf_range(7.,13.)
    sparks.incoming=warning
    sparks.breeze=dynamics.wind if dynamics else Vector3.ZERO
    var clip=sparks.clip
    var controlled:bool=clip.active and clip.round_id in [2101,2201]
    var before:Vector3=clip.point
    if controlled:clip.steer(dt,player,hud.round_drag)
    sparks.tick(dt,player,camera.basis,comet_view)
    if clip.active and ((sector and tag_target<0 and sector.trace(before,clip.point,true)) or clip.point.y<=_ground(clip.point)):
        clip.active=false
        sparks.miss()
        sparks.token.hide()
        sparks.sweep=0.
    if controlled and clip.active and comet_view and comet_view.touch_actor(self,before,clip.point,16. if clip.round_id==2101 else 12.):
        clip.active=false
        sparks.sweep=0.
        sparks.token.hide()
        if phase=="end":return
    if tag_target>=0 and sparks.lost:missed=true
    if tag_target>=0 and missed:
        tag_target=-1
        if focus_ring.flash<=0.:_say("Мимо")
    elif tag_target>=0 and sparks.sweep<=0:
        bot_out(traffic.bots[tag_target])
        if phase=="end":return
    if not player.airborne:
        warning=0.
        return
    if warning>0:
        warning=maxf(0.,warning-dt)
        if warning==0.:
            rivals.hit(sparks.opponent,true)
            _say("Ответный ход   −1")
            alert_time=randf_range(10.,17.)
    elif nearest:
        alert_time-=dt
        if alert_time<=0 and rivals.can_reply(nearest) and _seen_by(nearest,player):
            var model=nearest.get_child(0)
            if not model.get("wing") or model.wing.count<=0:
                alert_time=2.
                return
            var incoming_key:int=model.wing.key_at(model.wing.count-1)
            sparks.begin_reply(nearest,model.wing.pop())
            warning=3.5
            if sortie.live:sortie.live.on_warning(nearest,incoming_key)
            if not sortie.live or sortie.live._warned:sound.cue("warning")

func _say(s:String):
    notice_time=2.1
    notice_text=s

func _tips(dt):
    notice_time-=dt
    hint=""
    if notice_time>0:
        hint=notice_text
        return
    if phase=="runway" and not ground_drive.active and sortie.live and sortie.live.scenario:
        hint=sortie.live.scenario.landing_hint()
        if not hint.is_empty():return
    if turnaround and phase=="runway" and craft.wing.count<craft.wing.capacity and _at_base(player.position) and not ground_drive.active:
        hint="Остановись для пополнения" if player.speed>.16 else "Убери тягу для пополнения"
    elif ground_drive.active:
        hint="Руление   ·   %s   ·   до 25 км/ч"%("назад" if ground_drive.reverse else "вперёд")
    elif up.has("aero") and up.aero.training:
        if altitude<85. and player.airborne and player.velocity.y< -6.:hint="Быстрое снижение"
    elif escort:
        if player.stalled:hint="Сваливание"
        elif clock<10. and not escort.following:hint="Нажми «В строй» для удержания курса"
        elif altitude<100. and player.velocity.y< -6.:hint="Низкая высота"
    elif director and director.step in ["brake","stop","land","glide"]:return
    elif player.is_rotor():
        if phase=="runway":hint="Подними шаг выше 50% для взлёта"
        elif returning:hint="Возврат в долину"
        elif player.velocity.y< -6 and altitude<80.:hint="Быстрое снижение"
        elif player.rotor.manual and clock<9.:hint="«Висение» выровняет вертолёт"
        elif clock<8.:hint="Нажми «Стабилизация» для ручного пилотажа"
    elif phase=="runway":
        if player.speed < player.takeoff_speed:
            hint="Увеличь тягу до 100%" if throttle<.95 else "Разгон до %d км/ч"%ceili(player.takeoff_speed*3.6)
        else:
            hint="Потяни ручку "+("вверх" if invert else "вниз")+" для взлёта"
    elif phase=="flight":
        if returning: hint="Возврат в долину"
        elif player.stalled and not player.acro: hint="Сваливание"
        elif maxf(absf(player.position.x),absf(player.position.z))>(sortie.field.HALF if sortie.field else Registry.HALF)-2500.: hint="Граница карты  /  Разворот"
        elif altitude<100 and player.velocity.y< -6: hint="Низкая высота"
        elif clock<5. and show_look_tip: hint="Свайп по небу · двойной тап для возврата" if hud._option6("reset",true) else "Веди пальцем по небу для обзора"
        elif clock<9. and gear_down and not player._fixed_gear and altitude>35.: hint="Шасси выпущены"
        elif altitude<130. and player.velocity.y< -1. and player.gear<.999 and absf(player.position.x)<180 and absf(player.position.z)<2400.: hint="Выпусти шасси"

func _cast():
    var key:int=sortie.live.round_id() if sortie.live else 902
    var mode:=Stores.mode(key)
    tag_target=focus_ring.index if mode<Stores.MANUAL and focus_ring.ready else -1
    if sortie.live:
        sortie.live.fired_type=mode
        if tag_target>=0 and sortie.live.cfg.radar==2:sortie.live.tracking=focus_ring.current
    missed=tag_target<0
    var nearby:bool=not missed and player.position.distance_squared_to(focus_ring.current.position)<=focus_ring.HANDOVER*focus_ring.HANDOVER
    focus_ring.begin_round_point(tag_target,key,nearby)
    if comet_view:comet_view.keep_tail(sparks)
    var offset:Vector3=comet_view.rail() if player.is_rotor() else craft.wing.pop() if craft.wing else Vector3.ZERO
    sparks.start_effect(focus_ring.current if not missed else null,player,offset,key)
    if missed:sparks.miss()

func _series_tap():
    if not comet_view or comet_view.delay>.0001 or comet_view.remaining<=0:return
    if tag_target<0 and focus_ring.ready and sortie.live.guidance()==Stores.IR and not (sector and sector.ground_mode):
        _cast()
        comet_view.add_token(self,sparks.token)
    else:comet_view.add_token(self)

func action(key:String):
    if paused or starting or phase in ["menu","end"]: return
    if sortie.live and sortie.live.action(key):return
    if player.is_rotor() and player.rotor_action(key,self):return
    plus.emit("action",key)
    match key:
        "clean":
            hidden_ui=not hidden_ui
            hud.clear_input(true)
            hud.modulate.a=0. if hidden_ui else 1.
        "mini":
            map_scale=map_scale%3+1
            _persist_in=1.
        "status":condition.expanded=0. if condition.expanded>0. else 4.
        "domain":
            if sector:sector.switch()
        "drop":
            if arena:arena.trigger()
            elif sector and sector.capacity and not sector.trigger() and sector.stock<=0:_say("Нет ФАБ   ·   Пополнение на базе")
        "taxi_control":
            if ground_drive.active:ground_drive.leave(self)
            else:ground_drive.enter(self)
            sound.cue("click")
        "taxi_back","taxi_forward":
            ground_drive.choose(self,key=="taxi_back")
            sound.cue("click")
        "skip":
            if phase=="taxi":
                taxi_time=16.
                _taxi(0.)
                _follow(1.)
                recorder.tick(self,0.)
                world.reset_physics_interpolation()
        "gear":
            if player._fixed_gear: return
            if phase!="flight" or not player.airborne:
                _say("Шасси на земле заблокированы")
                return
            gear_down=not gear_down
            sound.cue("select")
        "flap":
            if player._fixed_gear: return
            flap_down=not flap_down
            sound.cue("click")
        "acro":
            player.acro=not player.acro
            sound.cue("select")
            _say("Пилотаж   /   Вкл" if player.acro else "Пилотаж   /   Выкл")
        "side":
            if arena:arena.monitor.toggle()
        "station":
            if escort:escort.toggle()
        "chart":
            if phase=="taxi": return
            hud.clear_input(true)
            paused=true
            hud.queue_redraw()
            performance.sync(self,true)
            map_visible=true
            sound.fly_by(null,null)
            screen=load("res://missions/airbridge/route_chart.gd" if escort else "res://sortie/chart.gd" if arena else "res://flight/chart.gd").new()
            screen.game=self
            add_child(screen)
        "watch":
            if arena:arena.monitor.toggle()
            elif sector and sector.ground_mode and sector.capacity:sector.monitor.toggle()
            elif comet_view:
                comet_view.toggle()
                if comet_view.armed:_say("Камера включится при следующем пуске")
        "camera":
            if comet_view and comet_view.letterbox():
                comet_view.cancel()
                return
            distance_mode=(distance_mode+1)%5
            _say(["Сзади","Дальний вид","Кабина","С земли","Облёт"][distance_mode])
            sound.cue("click")
        "pause":
            hud.clear_input(true)
            paused=true
            hud.queue_redraw()
            performance.sync(self,true)
            sound.fly_by(null,null)
            _screen("pause")
        "cycle":
            if focus_ring and phase=="flight":focus_ring.cycle(self)
        "tag":
            if free_flight or tag_cd>0: return
            if sector and sector.ground_mode and sector.capacity:
                action("drop")
                return
            if phase!="flight":
                _say("Сначала взлети")
            elif player.is_rotor():
                if comet_view.remaining<=0:_say("Ракеты закончились")
                else:_series_tap()
            elif craft.wing and craft.wing.count<=0:
                _say("Ракеты закончились   ·   Вернись на базу")
            elif tag_target<0:
                _cast()
                if comet_view:comet_view.track(sparks.token)
                tag_cd=Rules.TAG_DELAY
                sound.cue("launch")
            else:_say("Предыдущий пуск ещё в полёте")
        "flare":
            if free_flight or flare_cd>0 or phase!="flight": return
            sparks.embers.open(player,true)
            sound.cue("flare")
            flare_cd=8.
            if warning>0:
                sparks.break_reply()
                warning=0.
                alert_time=randf_range(9.,16.)
                _say("Ответный ход сброшен")

func _input(e):
    if observer:return
    if comet_view and e is InputEventKey and not e.echo and e.keycode==KEY_SPACE:
        comet_view._keyboard=e.pressed and not paused and phase=="flight"
    if e is InputEventJoypadButton and e.pressed and pad_enabled and e.device==_pad_id:
        if paused and e.button_index in [JOY_BUTTON_START,JOY_BUTTON_B]:
            screen.back()
            return
        if phase=="menu" and screen.panel=="" and not is_instance_valid(screen.editor) and e.button_index==JOY_BUTTON_A:screen._click("start")
        var commands:={JOY_BUTTON_DPAD_RIGHT:"station" if escort else "drop",JOY_BUTTON_START:"pause",JOY_BUTTON_X:"camera",JOY_BUTTON_Y:"gear",JOY_BUTTON_A:"skip" if phase=="taxi" else "flap",JOY_BUTTON_BACK:"chart",JOY_BUTTON_DPAD_UP:"acro",JOY_BUTTON_DPAD_DOWN:"status",JOY_BUTTON_DPAD_LEFT:"camera"}
        if commands.has(e.button_index):action(commands[e.button_index])
        return
    if not e is InputEventKey or not e.pressed or e.echo or paused or phase in ["menu","end"]: return
    var keys:={KEY_N:"domain",KEY_TAB:"cycle",KEY_P:"station",KEY_U:"manual",KEY_T:"watch",KEY_ESCAPE:"pause",KEY_C:"camera",KEY_H:"clean",KEY_SPACE:("drop" if range_mode else "tag"),KEY_F:"flare",KEY_ENTER:"skip",KEY_G:"gear",KEY_Z:"flap",KEY_X:"acro",KEY_M:"chart"}
    if keys.has(e.keycode):
        get_viewport().set_input_as_handled()
        action(keys[e.keycode])

func _notification(what):
    if not is_node_ready(): return
    if what==NOTIFICATION_APPLICATION_FOCUS_OUT and comet_view:comet_view.cancel()
    if what==NOTIFICATION_WM_GO_BACK_REQUEST:
        if is_instance_valid(screen):
            if phase=="menu" and screen.panel=="": get_tree().quit()
            else: screen.back()
        else: action("pause")
    elif what==NOTIFICATION_APPLICATION_RESUMED:
        performance.focus(self,true)
    elif what==NOTIFICATION_APPLICATION_PAUSED:
        action("pause")
        plus.emit("suspend")
        performance.focus(self,false)
        save_state()
    elif what==NOTIFICATION_OS_MEMORY_WARNING:
        performance.trim_memory()
        apply_options()

func _process(dt):
    if starting and not is_instance_valid(world):return
    performance.poll(self,dt)
    if paused:
        sound.mix_state("end",kind,0.,0.,false,dt)
    elif phase=="menu" or phase=="end":
        sound.mix_state(phase,kind,0.,0.,false,dt)
    elif player:
        craft.animate(dt,player.engine)
        sound.mix_state(phase,kind,player.engine,player.speed,player.airborne,dt)
    if sortie.live and is_instance_valid(sortie.live.surface_sounds):sortie.live.surface_sounds.mix(dt)
    if radio:radio.tick(self,dt)
    if audio_world:audio_world.tick(dt)
    plus.tick()
    plus.emit("ui",dt)
    if not paused and phase in ["flight","taxi","runway"] and is_instance_valid(camera):plus.emit("view",dt)
    if is_instance_valid(hud) and not paused:
        _hud_clock+=dt
        if _hud_clock>=1./60.-.0001:
            _hud_clock=0.
            hud.queue_redraw()
