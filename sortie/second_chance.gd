extends RefCounted
## Memory only. A second flight gets a new scene, no profile write path.
## The source match and its rewards have already been committed. No nodes,
## signals or references to that scene travel through the transition.
const META:="pz_recovery"
const INTERVAL:=.25
const SLOTS:=65
const BACK:=8.
const PLAYER:=[&"transform",&"velocity",&"speed",&"airborne",&"pitch",&"heading",&"roll",&"engine",&"takeoff_speed",&"stalled",&"store_loss",&"gear",&"flap",&"acro",&"stability_assist",&"_path",&"_roll_rate",&"_pitch_rate",&"_yaw_rate",&"_incidence",&"_last_ground",&"_low_speed_time",&"_brake_pressure",&"_tyre_slip",&"_fall_time",&"_recovery_lag",&"_skim_used",&"skidding",&"gear_failure",&"wind",&"disturbance",&"mass_ratio",&"sweep_bonus"]
const LIVE:=[&"thermal",&"chaff"]
const TYPE:=[&"gear_down",&"flap_down",&"sticks",&"pedals",&"throttle",&"last_air",&"distance_mode",&"altitude",&"clock",&"lives",&"flare_cd",&"tag_cd",&"cam_frame"]
const ENGINE:=[&"fuel",&"custom_fuel",&"_has_flown",&"wind",&"mach",&"ground_speed",&"_ground_sample",&"burn_rate",&"buffeting",&"air_temp",&"sound_speed",&"supersonic",&"wear",&"_forecast",&"compression",&"legs"]
const INNER:=[&"parts",&"leak",&"seal",&"burning",&"flame_time",&"extinguishers",&"gear_fault",&"flap_fault",&"auxiliary",&"_external",&"_fast_gear",&"_fast_flap",&"_old_fuel",&"panels",&"locks",&"damaged_leg",&"released",&"jammed_gear",&"manual_trim",&"_trim_axis",&"trim_axis",&"_stick",&"_motor_out",&"_thermal_id",&"_fixing",&"_jammed",&"_was_ground"]
const PANEL:=[&"wear",&"strain",&"jam",&"stuck",&"detached",&"roll_bias",&"lift",&"response",&"frame",&"total",&"last",&"last_local",&"_load_side"]
const DAMAGE:=[&"integrity",&"_stress",&"effects",&"cracked",&"_wear",&"_damage_taken",&"_fault_time",&"_stall_time",&"_heat_time"]
const GUN:=[&"remaining",&"heat",&"locked",&"_delay"]
const HELI:=[&"hold",&"manual",&"independent_pedals",&"_lift",&"_rates",&"_disc",&"_last_bank",&"_initial"]
const PILOT:=[&"load_g",&"fatigue",&"negative",&"unconscious",&"_ease",&"_cooldown",&"_last"]
const RIG:=[&"vector_mode",&"vector_power",&"_hovering",&"hook_down",&"chute_open",&"chute_spent",&"chute_ratio",&"_vto_pitch",&"_vto_roll",&"_vto_yaw"]
const BRIDGE:=[&"metres",&"origin",&"lost",&"_last_leg",&"_start_time",&"_saved_step",&"_clock"]
const FRIEND:=[&"stage",&"location",&"speed",&"distance",&"destination",&"target",&"gate",&"clock",&"link",&"confidence",&"gear",&"heading",&"bank",&"_scan",&"_lost",&"_at",&"_touchdown",&"_route",&"_arc",&"_node",&"_preset",&"_station",&"_sign",&"_gate_height",&"_title"]
var _next:=0.
var _cursor:=0
var _ready:=false
var _ring:Array[Moment]=[]

class Moment:
    var t:=-1.
    var world:Array=[]
    var pilot:Array=[]
    var movement:Array=[]
    var internals:Array=[]
    var panels:Array=[]
    var condition:Array=[]
    var gun:Array=[]
    var rotor:Array=[]
    var physiology:Array=[]
    var rig:Array=[]
    var active:Array=[]
    var friend:Array=[]
    var bridge:Array=[]
    var mate:=Transform3D.IDENTITY
    var reserve:=false
    var missiles:=0
    var rails:=0
    var load:=Vector2i(-1,0)
    var sight:=0
    var radar:=0
    var decoy:=0

class Ticket:
    var moment:Moment
    var vehicle:int
    var region:int
    var weather:int
    var active:Dictionary
    var layout:Dictionary
    var combat:=false
    var frontier:=false
    var escort:=false
    var stretch:=0.
    var goal:=""

func setup(g):
    _ready=g.demo_id<0 and g.get("recovery")==null
    if not _ready:return
    for i in SLOTS:_ring.append(Moment.new())

static func _capture(subject,keys:Array,buffer:Array):
    if buffer.is_empty():buffer.resize(keys.size())
    for i in keys.size():
        var value=subject.get(keys[i])
        buffer[i]=value.duplicate() if value is Array or value is PackedFloat32Array or value is PackedVector3Array else value

static func _place(subject,keys:Array,buffer:Array):
    if buffer.size()!=keys.size():return
    for i in keys.size():
        var value=buffer[i]
        subject.set(keys[i],value.duplicate() if value is Array or value is PackedFloat32Array or value is PackedVector3Array else value)

func tick(g):
    if not _ready or g.recorder.now<_next:return
    _next=g.recorder.now+INTERVAL
    var live=g.sortie.live
    var p=g.player
    if not p.airborne or p.crashed or g.lives<=0 or live.escape.requested or live.crew.step<3:return
    var f:=_ring[_cursor]
    f.t=g.recorder.now
    _cursor=(_cursor+1)%SLOTS
    _capture(g,TYPE,f.world)
    _capture(p,PLAYER,f.pilot)
    _capture(g.dynamics,ENGINE,f.movement)
    _capture(live.health,INNER,f.internals)
    _capture(live.health.spar,PANEL,f.panels)
    _capture(g.condition,DAMAGE,f.condition)
    if g.pulses:_capture(g.pulses.stock,GUN,f.gun)
    if p.is_rotor():_capture(p.rotor,HELI,f.rotor)
    _capture(live.crew,PILOT,f.physiology)
    _capture(live.rig,RIG,f.rig)
    _capture(live,LIVE,f.active)
    if live.rescue:
        _capture(live.rescue,FRIEND,f.friend)
        f.mate=live.rescue.mate.transform
    if g.escort:_capture(g.escort,BRIDGE,f.bridge)
    f.reserve=live.support.priority
    f.sight=live.cfg.visor
    f.radar=live.cfg.radar
    f.decoy=live.cfg.counter
    if g.craft.wing:f.rails=g.craft.wing.loaded
    f.missiles=g.craft.wing.count if g.craft.wing else g.comet_view.remaining if p.is_rotor() and g.comet_view else 0
    var site=g.sector if g.sector else g.arena
    if site:f.load=Vector2i(site.fab,site.stock)

func select(now:float)->Moment:
    if not _ready:return null
    var best:Moment
    var distance:=INF
    # Prefer the last flying sample eight seconds before the incident.
    # A shorter sortie can still be recovered from its first airborne sample.
    for f in _ring:
        if f.t<0. or f.t>now-.15:continue
        var age:=absf(now-BACK-f.t)
        if age<distance:
            distance=age
            best=f
    return best

func ticket(g)->Ticket:
    var f:=select(g.recorder.now)
    if not f:return null
    var item:=Ticket.new()
    item.moment=f
    item.vehicle=g.vehicle_id()
    item.region=g.region
    item.weather=g.weather
    item.active=g.sortie.active.duplicate(true)
    item.active.radar=f.radar
    item.active.visor=f.sight
    item.active.counter=f.decoy
    item.combat=g.traffic!=null and g.sortie.current.is_empty()
    item.frontier=g.sortie.field!=null
    item.escort=is_instance_valid(g.escort)
    if g.sortie.live.rescue or g.player.deck_mode or g.sortie.current.get("water",false) or g.sortie.current.has("cells"):
        item.layout=g.sortie.current.duplicate(true)
        if not item.layout.get("rescue",false) and not g.player.deck_mode and not item.layout.get("water",false):item.layout.type=5
        item.layout.erase("series")
        item.layout.limit=0
    item.stretch=g.recorder.now-f.t
    item.goal="Повтори посадку" if not g.sortie.live.rescue else "Спаси пару"
    return item

func start(g)->bool:
    if g.phase!="end" or g.starting:return false
    var item:Ticket=g.recovery if g.recovery else ticket(g)
    if not item:return false
    var tree:SceneTree=g.get_tree()
    tree.set_meta(META,item)
    g.starting=true
    var ok:=tree.change_scene_to_file("res://main.tscn")==OK
    if not ok:
        tree.remove_meta(META)
        g.starting=false
    return ok

static func launch(g):
    var item:Ticket=g.recovery
    g.select_vehicle(item.vehicle)
    g.region=item.region
    g.weather=item.weather
    g.range_mode=item.frontier
    g.slalom=false
    g.free_flight=true
    g.wing=0
    g.mission=-1
    g.contract=-1
    g.practice_start=1
    g.sortie.scenario=item.layout.duplicate(true)
    g.screen.panel="loading"
    await g.launch(item.escort)

static func restore(g):
    var live=g.sortie.live
    var f:Moment=g.recovery.moment
    var p=g.player
    _place(g,TYPE,f.world)
    _place(p,PLAYER,f.pilot)
    _place(g.dynamics,ENGINE,f.movement)
    _place(live.health,INNER,f.internals)
    _place(live.health.spar,PANEL,f.panels)
    _place(g.condition,DAMAGE,f.condition)
    if g.pulses:_place(g.pulses.stock,GUN,f.gun)
    if p.is_rotor():_place(p.rotor,HELI,f.rotor)
    _place(live.crew,PILOT,f.physiology)
    _place(live.rig,RIG,f.rig)
    _place(live,LIVE,f.active)
    live.crew.step=3
    g.phase="flight"
    if live.rescue and f.friend:
        var pair=live.rescue
        _place(pair,FRIEND,f.friend)
        pair.mate.transform=f.mate
        pair._trail.emitting=pair.stage<pair.Stage.ROLL
        pair._say_time=0.
        pair._status()
    if g.escort:
        _place(g.escort,BRIDGE,f.bridge)
        g.escort.land.stream(g.escort.metres,g.escort.origin)
        g.escort._place()
    if f.reserve:live.support.reserve(true)
    for k in range(1,live.sections.TOTAL):
        if live.health.spar.lost(k):live.sections.detach(p,k,p.velocity)
    live.sections.bend(p,live.health.spar.bend_mask())
    # The loose parts already fell in the original sortie.
    for scrap in live.sections._pool:
        if scrap.slot:live.sections._remove(scrap)
    if g.craft.wing:g.craft.wing.restore_load(f.rails)
    if g.comet_view and p.is_rotor():g.comet_view.remaining=f.missiles
    var site=g.sector if g.sector else g.arena
    if f.load.x>=0 and site:site.stock=f.load.y
    g.craft.engine_out=live.health._motor_out
    live.health._show_fire(live.health.burning)
    if live.rig.external:live.rig.external.visible=live.health._external
    g.condition.apply(g)
    g._mechanisms(0.,g.sticks,g.pedals)
    g._current_cam=-1
    if g.distance_mode>=3:g.distance_mode=0
    g._follow(.35)
    if g.sortie.field:g.sortie.field.stream(p.position)
    g._say("Вторая попытка   ·   %.1f с до события   ·   без наград"%g.recovery.stretch)
