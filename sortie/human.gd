extends RefCounted
## Crew response is driven by simulation ticks, never HUD refresh rate.
const Cabin=preload("res://cockpit/cabin.gd")
const TASKS:=["ВКЛЮЧИТЬ ПИТАНИЕ","ЗАПУСТИТЬ ДВИГАТЕЛЬ","ЗАПУСК"]
var g
var level:=0
var step:=3
var spin:=0.
var load_g:=1.
var fatigue:=0.
var negative:=0.
var unconscious:=0.
var events:=0
var _ease:=0.
var _cooldown:=0.
var _last:=Vector3.ZERO
var _mask:AudioStreamPlayer
var _glass:ColorRect
var _power:=1.
var _ready:=false

func setup(context):
    g=context
    level=g.sortie.active.realism
    _last=g.player.velocity
    if level==2 and not g.player.airborne and not g.escort and not g.slalom:
        step=0
        g.player.engine=0.
        g.throttle=0.
    if level==2 and g.player.is_rotor():g.player.rotor.manual=true
    _glass=ColorRect.new()
    _glass.name="Crew"
    _glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
    var m:=ShaderMaterial.new()
    m.shader=preload("res://sortie/strain.gdshader")
    _glass.material=m
    _glass.hide()
    g.hud.add_child(_glass)
    _glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _mask=AudioStreamPlayer.new()
    _mask.name="MaskExterior"
    _mask.stream=Cabin.mask_loop()
    _mask.bus=g.sound._buses[4]
    _mask.volume_db=-38.
    g.player.add_child(_mask)

func rectangle(h)->Rect2:
    var area:Rect2=h._area
    var dim:=Vector2(minf(area.size.x*.65,364.),70.)
    return Rect2(Vector2(area.get_center().x-dim.x*.5,area.end.y-dim.y-35.),dim)

func press():
    if step==0:
        g.sound.cue("on")
        step=1
    elif step==1:
        step=2
        spin=0.
        g.sound.cue("start")

func warm_up(dt:float):
    g.throttle=0.
    if step==2:
        spin=minf(1.,spin+dt*.405)
        g.player.engine=.18*smoothstep(0.,1.,spin)
        if spin>=1.:
            step=3
            g.sound.cue("confirm")
            g._say("Запуск завершён")
            g.hud.clear_input()
    else:g.player.engine=0.
    g._follow(dt)
    g.hud.queue_redraw()

func paint(h):
    var rect:=rectangle(h)
    h._plate(rect,h.GOLD,true)
    var center:=rect.get_center()
    var text:String=TASKS[step]
    if step==2:text+="    %d%%"%roundi(spin*100.)
    h._text("СИМУЛЯТОР    /    %d ИЗ 2"%mini(2,step+1),center-Vector2(0,12.),14,h.GOLD)
    h._text(text,center+Vector2(0,11.),20,h.WHITE)
    if step==2:
        var a:=rect.position+Vector2(16,rect.size.y-5)
        h.draw_line(a,a+Vector2.RIGHT*((rect.size.x-32.)*spin),h.GOLD,2.4)

func before(dt:float):
    var p=g.player
    if level==2:
        p.stability_assist=false
        p.assist_blend=0.
    elif level==1:p.assist_blend=minf(.46,p.assist_blend)
    # A slow return of control avoids a full-stick step on recovery.
    _power=move_toward(_power,0. if unconscious>0. else 1.,dt*(5. if unconscious>0. else 1.65))

func exposure(dt:float,value:float,skill:int):
    load_g=lerpf(load_g,clampf(value,-12.,15.),1.-exp(-dt*11.))
    var resilience:=1.+.054*skill
    var gain:=.22 if level==0 else 1.
    var positive:=smoothstep(3.55*resilience,7.15*resilience,load_g)
    var red:=smoothstep(1.58*resilience,4.35*resilience,-load_g)
    fatigue=clampf(fatigue+dt*(.43*positive-.31*(1.-positive)),0.,1.)
    negative=clampf(negative+dt*(.62*red-.47*(1.-red)),0.,1.)
    _cooldown=maxf(0.,_cooldown-dt)
    unconscious=maxf(0.,unconscious-dt)
    if level>0 and _cooldown<=0. and fatigue>=.97:
        unconscious=2.2
        _cooldown=6.5
        events+=1
    _ease=move_toward(_ease,1. if unconscious>0. else 0.,dt*(3.25 if unconscious>0. else 1.1))
    if not _glass:return
    var strain:=maxf(fatigue,negative)*gain
    _glass.visible=(strain>.012 or _ease>.002) and not g.paused
    if _glass.visible:
        var limiter:=.78 if g.up.has("mobile") and g.up.mobile.prefs.get("reduced",false) else 1.
        _glass.material.set_shader_parameter("exposure",Vector3(fatigue*gain,negative*gain,_ease*.994)*limiter)
    var hear:bool=strain>.15 and not g.cabin.enabled and g.phase=="flight" and not g.paused
    if hear:
        if not _mask.playing:_mask.play()
        _mask.pitch_scale=1.+strain*.74
        _mask.volume_db=-35.+strain*15.
    elif _mask.playing:_mask.stop()

func tick(dt:float):
    var p=g.player
    var measured:=1.
    if p.airborne and _ready:
        measured=((p.velocity-_last)/maxf(dt*9.81,.001)+Vector3.UP).dot(p.basis.y)
    _ready=p.airborne
    _last=p.velocity
    var previous:=events
    exposure(dt,measured,g.sortie.active.skills[0])
    if previous!=events:
        g.condition._note("Потеря сознания")
        g.sortie.live.logbook.add("Перегрузка · потеря сознания")
        g._say("Перегрузка   /   потеря сознания")

func stop():
    if _mask:_mask.stop()
    if _glass:_glass.hide()
