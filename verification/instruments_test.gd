extends SceneTree
# Local, isolated scene. No writes to the pilot profile or actual game.
const HUD=preload("res://flight/hud.gd")
const Player=preload("res://flight/player.gd")
class Pilot extends RefCounted:
    var layout:Dictionary={}
    var phase:="flight"
    var paused:=false
    var kind:=0
    var free_flight:=false
    var throttle:=.63
    var altitude:=878.
    var warning:=0.
    var can_score:=false
    var hint:=""
    var nearest
    var score:=3
    var lives:=2
    var tag_cd:=0.
    var flare_cd:=0.
    var looking:=Vector2.ZERO
    var player
    var instruments:Array=[]
    var trial
    var clock:=3723.
    var terrain:float=0.
    func _ground(point:Vector3) -> float:return terrain if point.z<3900. else 0.

var g:=Pilot.new()
var h=HUD.new()
var p=Player.new()
var checks:=0
var failures:=0
func _initialize():call_deferred("_start")
func expect(ok:bool,label:String):
    checks+=1
    if not ok:
        failures+=1
        push_error(label)

func _create():
    g.player=p
    g.instruments.resize(HUD.OPTIONS.size())
    g.instruments.fill(false)
    root.add_child(p)
    p.air_start(1,Vector3(0,878,4000.),0.)
    h.game=g
    root.add_child(h)
    h.set_physics_process(false)
    h._sync_options()

func _start():
    _create()
    expect(HUD.OPTIONS.size()==10,"options")
    for idx in HUD.OPTIONS.size():
        expect(HUD.OPTIONS[idx].length()<=26,"label")
        expect(not h._on(idx),"default")
        g.instruments[idx]=true
        h._sync_options()
        expect(h._on(idx),"independent activation")
        h.queue_redraw()
        await process_frame
        g.instruments[idx]=false
    expect(h._format_distance(330.)=="330 м","metric")
    expect(h._format_distance(10100.)=="10.1 км","metric range")
    g.instruments.fill(true)
    h._sync_options()
    expect(h._format_distance(1852.)=="1.9 км","always kilometres")
    expect(h._format_distance(30.48)=="30 м","always metres")
    expect(h._elapsed(125.)=="02:05","clock")
    expect(h._elapsed(3723.)=="1:02:03","full hours")
    expect(h._display_hint("Разгон до 216 км/ч")=="Разгон до 216 км/ч","takeoff prompt")
    expect(h._flight_offset(p).is_zero_approx(),"vector level")
    g.terrain=920.
    h._update_gauges(p,.016)
    expect(h._terrain_alert and h._terrain_ahead,"rising ground anticipation")
    g.terrain=0.
    h._update_gauges(p,.15)
    expect(not h._terrain_alert,"terrain clear")
    expect(is_zero_approx(h._runway_bearing(p)),"runway north")
    p.position.x=4000.
    expect(is_equal_approx(h._runway_bearing(p),-PI*.25),"runway northwest")
    p.basis=Basis(Vector3.RIGHT,deg_to_rad(20.))
    expect(absf(h._incidence(p)-20.)<.01,"positive incidence")
    expect(h._flight_offset(p).y>0,"flight vector below nose")
    p.basis=Basis.IDENTITY
    for i in 200:
        h._update_gauges(p,.016)
    expect(absf(h._load-1.)<.001,"level")
    expect(absf(h._button_alpha-.40)<.001,"idle fade")
    h._held[1]="stick"
    h._update_gauges(p,.016)
    expect(h._button_alpha==1.,"wake")
    h._held.clear()
    for i in 60:
        p.velocity.y+=9.81/60.
        h._update_gauges(p,1./60.)
    expect(absf(h._load-2.)<.02,"2G")
    g.altitude=20.
    p.velocity.y=-2.
    h._update_gauges(p,.016)
    expect(h._terrain_alert,"low terrain")
    g.altitude=170.
    p.velocity.y=-105.
    h._update_gauges(p,.016)
    expect(h._terrain_alert,"rapid descent")
    g.altitude=12.
    p.position=Vector3(0,12,950)
    p.velocity=Vector3(0,-2,-60)
    p.speed=60.
    p.gear=1.
    h._update_gauges(p,.016)
    expect(not h._terrain_alert,"gentle runway landing exemption")
    p.gear=0.
    h._update_gauges(p,.016)
    expect(h._terrain_alert,"gear raised")
    for bank in [0.,PI*.5,PI,-PI*.5]:
        p.roll=bank
        p.basis=Basis(Vector3.FORWARD,bank)
        h.queue_redraw()
        await process_frame
    g.instruments=[]
    h._sync_options()
    h._update_gauges(p,.016)
    expect(not h._terrain_alert and h._button_alpha==1.,"defaults restored")
    h.free()
    p.free()
    print("[Instruments] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
