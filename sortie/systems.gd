extends RefCounted
## Existing structural sections remain authoritative. Five internal systems
## take secondary damage, without a second player health bar.
const Fleet=preload("res://fleet/catalog.gd")
const NAMES:=["Баки","Приводы","Радиостанция","Защита кабины","Электрика"]
const INFO:=["Утечку устраняет протектор или ремонт","Снижается скорость отклика","Сокращается обзор локатора","Снижает вторичные повреждения","Питает оптику и обзор"]
const TANKS:=[.35,.55,.75,1.]
var g
var p
var cfg:Dictionary
var parts:Array[float]=[100.,100.,100.,100.,100.]
var leak:=0.
var seal:=0.
var burning:=false
var flame_time:=0.
var extinguishers:=1
var gear_fault:=false
var flap_fault:=false
var auxiliary:=0.
var _external:=false
var _fast_gear:=0.
var _fast_flap:=0.
var _restore:=0.
var _old_fuel:=1.
var tuned:Dictionary
var _flame:CPUParticles3D
var _smoke:CPUParticles3D
var _tech:=0
var _repair:=false
var _airframe:=0
var _motor:=0
var _steer:=0
var _lining:=0
var _damage_id:=-1
var _mark_time:=0.
var _jammed:=false
var _breakage:=false

func setup(game,keep:bool):
    g=game
    p=g.player
    cfg=g.sortie.active
    _airframe=cfg.mods[1]
    _motor=cfg.mods[0]
    _steer=cfg.mods[2]
    _lining=cfg.mods[3]
    _tech=cfg.skills[1]
    _breakage=cfg.wear
    # Profiles from the first three slots are shared constants in older builds.
    p._profile=p._profile.duplicate()
    p._profile.power*=1.+_motor*.046
    p._profile.spool*=1.+_motor*.042
    p._profile.load_limit*=1.+_airframe*.031
    p._profile.roll_rate*=1.+_steer*.042
    p._profile.pitch_rate*=1.+_steer*.023
    tuned=p._profile
    g.dynamics.custom_fuel=cfg.fuel!=3 or cfg.external or g.range_mode
    if not keep and cfg.fuel!=3:g.dynamics.fuel=TANKS[cfg.fuel]
    _old_fuel=g.dynamics.fuel
    _external=cfg.external
    auxiliary=.32 if _external else 0.
    if g.pulses:
        g.pulses.belt=cfg.belt
        g.pulses.stock._cost*=[1.,1.07,.945][cfg.belt]
    if g.arena:g.arena._service_time=5.-_tech*.68
    # Combat has one pooled, textured trail per burning aircraft. A
    # second emitter would sit between the wreck and its follow camera.
    if not g.air_effects and _breakage:
        _smoke=_effect(false)
        _flame=_effect(true)

func _effect(fire:bool)->CPUParticles3D:
    var fx:=CPUParticles3D.new()
    fx.emitting=false
    fx.amount=10 if fire else (12 if g.effective_quality==0 else 21)
    fx.lifetime=.32 if fire else 1.22
    fx.fixed_fps=20
    fx.local_coords=false
    fx.direction=Vector3.BACK
    fx.gravity=Vector3.UP*(3.3 if fire else 6.)
    fx.initial_velocity_min=3.
    fx.initial_velocity_max=10.
    fx.scale_amount_min=.41 if fire else .96
    fx.scale_amount_max=1.6 if fire else 2.45
    var colors=Gradient.new()
    colors.offsets=PackedFloat32Array([0.,.26,.78,1.])
    if fire:
        colors.colors=PackedColorArray([Color("ffffceef"),Color("ff9829d0"),Color("d323165f"),Color("8a180000")])
    else:
        colors.colors=PackedColorArray([Color("231e1afe"),Color("393a3cdc"),Color("4a4b5357"),Color("676b7100")])
    fx.color_ramp=colors
    var shape:=SphereMesh.new()
    shape.radial_segments=7
    shape.rings=3
    var mat:=StandardMaterial3D.new()
    mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.vertex_color_use_as_albedo=true
    mat.vertex_color_is_srgb=true
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    shape.material=mat
    fx.mesh=shape
    fx.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    fx.position=Vector3(.7,1.98,minf(6.,Fleet.LENGTH[g.vehicle_id()]*.3))
    g.craft.add_child(fx)
    return fx

func _show_fire(value:bool):
    if _flame:
        _flame.emitting=value
        _smoke.emitting=value

func mark(index:int,energy:float):
    if index<0 or index>=parts.size() or energy<=0.:return
    var shield:float=.105*parts[3]*.01+_airframe*.047
    parts[index]=maxf(0.,parts[index]-energy*(1.-shield))
    if index!=3:parts[3]=maxf(0.,parts[3]-energy*.19)
    _damage_id=index
    _mark_time=2.8
    if index==0 and parts[0]<83.:
        leak=(1.-parts[0]*.01)*.007*(1.-_lining*.155)
        seal=(18.-_lining*4.) if parts[0]>=19.-_lining*5. else -1.
        g._say("Утечка топлива   /   "+("герметизация" if seal>0. else "вернись на аэродром"))
    if index==4 and parts[4]<22.:_jammed=true

func impact(side:Vector3,strong:bool,heavy:bool):
    var part:=0 if absf(side.z)>absf(side.x) else 1 if side.x<0. else 2
    if heavy:
        mark(0,43.)
        if part!=0:mark(part,35.)
        if side.y>3.:mark(4,26.)
    else:mark(part,16.)
    var engines:float=minf(g.condition.integrity[4],g.condition.integrity[5])
    if not burning and (engines<57. or (strong and parts[0]<51.)):
        burning=true
        flame_time=0.
        _show_fire(true)
        g.sound.cue("warning")
        g._say("Пожар двигателя   /   Борт → Тушение")

func extinguish()->String:
    if not burning:return "Очагов огня нет"
    if extinguishers<=0:return "Нужна заправка огнетушителя"
    extinguishers-=1
    burning=false
    _show_fire(false)
    flame_time=0.
    g.sound.cue("flare")
    return "Пожар потушен. Двигатель требует ремонта"

func dump(tank:bool)->String:
    if not p.airborne:return "Сброс доступен в воздухе"
    if tank:
        if not _external:return "Подвесные баки отсутствуют"
        _external=false
        auxiliary=0.
        if g.sortie.live.rig.external:g.sortie.live.rig.external.hide()
        return "Подвесные баки сброшены"
    var initial:float=g.dynamics.fuel
    g.dynamics.fuel=minf(initial,maxf(.13,initial-.10))
    _old_fuel=g.dynamics.fuel
    return "Топливо   %d%%   /   резерв 13%%"%roundi(_old_fuel*100.)

func before():
    var h:float=parts[1]*.01
    var d=g.dynamics
    p.fuel_power=d.fuel+auxiliary>.00001
    p.engine_ceiling=minf(1.,.51 if burning else .72 if flame_time>16. else 1.)
    if g.condition.effects:
        p.engine_ceiling=minf(p.engine_ceiling,.62+.38*smoothstep(0.,65.,minf(g.condition.integrity[4],g.condition.integrity[5])))
    if d.mode==0:p.mass_ratio=1.+(.065*(d.fuel-.55) if d.custom_fuel else 0.)
    p.mass_ratio+=auxiliary*.13+(.03 if _external else 0.)
    p.bolt_drag=(.88 if _external else .0)+maxf(0.,1.-h)*.92
    p.gear_failure=gear_fault
    if gear_fault:
        g.gear_down=false
        p.gear=0.
    if flap_fault:
        g.flap_down=false
        p.flap=0.

func _stress(dt:float):
    if not _breakage or not Fleet.retractable(g.vehicle_id()):return
    var margin:=1.+_airframe*.045
    _fast_gear=move_toward(_fast_gear,3. if p.gear>.49 and p.speed>p.takeoff_speed*2.85*margin else 0.,dt)
    _fast_flap=move_toward(_fast_flap,3. if p.flap>.54 and p.speed>p.takeoff_speed*2.49*margin else 0.,dt)
    if _fast_gear>=2.45 and not gear_fault:
        gear_fault=true
        g.condition.mark(6,100.,"Срыв шасси")
        g._say("Шасси повреждены   /   аварийная посадка")
    elif _fast_flap>=1.97 and not flap_fault:
        flap_fault=true
        mark(1,38.)
        g._say("Закрылки сорваны   /   посадка без механизации")
    elif maxf(_fast_gear,_fast_flap)>.41 and g.notice_time<=0.:
        g._say("Превышение скорости   /   убери механизацию")

func _ground_service(dt:float):
    _restore+=dt
    if _restore<2.:return
    var amount:=dt*(9.+_tech*3.)
    _repair=parts.min()<100. or gear_fault or flap_fault or burning
    for i in parts.size():parts[i]=minf(100.,parts[i]+amount)
    if burning:
        burning=false
        _show_fire(false)
    extinguishers=1
    flame_time=0.
    seal=0.
    leak=0.
    if _external:auxiliary=minf(.32,auxiliary+dt*(.05+_tech*.014))
    if parts[4]>60.:_jammed=false
    if g.sortie.live.rig.chute_spent and _restore>=4.:g.sortie.live.rig.chute_spent=false
    if _restore>=6.-_tech*.9:
        if gear_fault:
            g.gear_down=true
            p.gear_failure=false
            p.skidding=false
            g.condition.integrity[6]=100.
        gear_fault=false
        flap_fault=false
    if _repair and parts.min()>=100. and not gear_fault and not flap_fault:
        g._say("Бортовые системы восстановлены")
        _repair=false

func tick(dt:float):
    _mark_time=maxf(0.,_mark_time-dt)
    var d=g.dynamics
    if p.airborne:
        _stress(dt)
        if _external and auxiliary>0.:
            var used:=maxf(0.,_old_fuel-d.fuel)
            var bonus:=minf(used,auxiliary)
            auxiliary-=bonus
            d.fuel=minf(1.,d.fuel+bonus)
        if burning:
            flame_time+=dt
            d.fuel=maxf(0.,d.fuel-.004*dt)
            if flame_time>16.:
                burning=false
                _show_fire(false)
                g.condition.mark(4,100.,"Пожар")
                g._say("Повреждение двигателя   /   мощность снижена")
        if leak>0.:
            d.fuel=maxf(0.,d.fuel-dt*leak)
            if seal>0.:
                seal-=dt
                if seal<=0.:
                    leak=0.
                    g._say("Бак загерметизирован")
    if not p.airborne and p.speed<.35 and g.throttle<.05 and g._at_base(p.position):
        _ground_service(dt)
    else:
        _restore=0.
        _repair=false
    _old_fuel=d.fuel
