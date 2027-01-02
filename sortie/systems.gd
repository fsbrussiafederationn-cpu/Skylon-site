extends RefCounted
## Existing structural sections remain authoritative. Five internal systems
## take secondary damage, without a second player health bar.
const Fleet=preload("res://fleet/catalog.gd")
const Panels=preload("res://sortie/spars.gd")
const Sections=Panels.Sections
const NAMES:=["Баки","Приводы","Радиостанция","Защита кабины","Электрика"]
const INFO:=["Утечку устраняет протектор или ремонт","Снижается скорость отклика","Связь с диспетчером и ведомым","Снижает вторичные повреждения","Питает оптику и обзор"]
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
var spar:=Panels.new()
var panels:=Vector2.ZERO
var locks:=7
var damaged_leg:=0
var released:=false
var jammed_gear:=false
var manual_trim:=0.
var _trim_axis:=0.
var trim_axis:=0.
var _stick:=Vector2.ZERO
var _ready:=false
var _id:=0
var _valves:=false
var _scar:=0
var _was_ground:=true
var _cause:PackedInt32Array
var _loads:=PackedFloat32Array()
var _fuel_trace:CPUParticles3D
var _fixing:=false
var _motor_out:=0
var _thermal_id:=4
var _engine_shut:=0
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
    _id=g.vehicle_id()
    spar.reset(_id)
    _cause.resize(Panels.LABELS.size())
    _loads.resize(5)
    panels=Vector2.ONE*p.flap
    locks=7 if p.gear>=.97 else 0
    extinguishers=_charges()
    _fuel_trace=_effect(false)
    _fuel_trace.color_ramp.colors=PackedColorArray([Color("ebfafc69"),Color("e1f8ff58"),Color("d4eef735"),Color("c6deea00")])
    _fuel_trace.amount=17 if g.effective_quality==0 else 31
    _fuel_trace.lifetime=.62
    _fuel_trace.scale_amount_min=.31
    _fuel_trace.scale_amount_max=1.09
    _fuel_trace.gravity=Vector3.DOWN*4.2
    _fuel_trace.position=Vector3(-1.,1.73,2.1)
    _was_ground=not p.airborne
    _airframe=cfg.mods[1]
    _motor=cfg.mods[0]
    _steer=cfg.mods[2]
    _lining=cfg.mods[3]
    _tech=cfg.skills[1]
    _breakage=cfg.wear or cfg.realism>0
    # Profiles from the first three slots are shared constants in older builds.
    p._profile=p._profile.duplicate()
    p._profile.power*=1.+_motor*.046
    p._profile.spool*=1.+_motor*.042
    p._profile.load_limit*=1.+_airframe*.031
    p._profile.roll_rate*=1.+_steer*.042
    p._profile.pitch_rate*=1.+_steer*.023
    tuned=p._profile
    g.dynamics.custom_fuel=cfg.fuel!=3 or cfg.external or g.range_mode or not g.free_flight or cfg.realism>0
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
    if index==1 and parts[1]<20. and not jammed_gear and not released and Fleet.retractable(_id):
        jammed_gear=true
        _note("Гидравлика · остановка стоек",Panels.SERVO)
    if index==0 and leak>0.:
        _fuel_trace.emitting=p.airborne
        _note("Бак пробит · идёт утечка",Panels.TANK)

func impact(side:Vector3,strong:bool,heavy:bool,point:=Vector3.INF):
    var at:Vector3
    if point.is_finite():at=p.to_local(point)
    else:
        var v:=side.normalized()
        at=Vector3(v.x*Fleet.SPAN[_id]*.39,1.96,v.z*Fleet.LENGTH[_id]*.286)
    var local_part:int=spar.classify(at)
    strike(local_part,69. if strong else 37.,at)

    var part:=0 if absf(side.z)>absf(side.x) else 1 if side.x<0. else 2
    if heavy:
        mark(0,43.)
        if part!=0:mark(part,35.)
        if side.y>3.:mark(4,26.)
    else:mark(part,16.)
    var engines:float=minf(g.condition.integrity[4],g.condition.integrity[5])
    if not burning and (engines<57. or (strong and parts[0]<51.)):
        burning=true
        _thermal_id=5 if Panels.twin(_id) and g.condition.integrity[5]<g.condition.integrity[4] else 4
        _note("Возгорание двигателя",Panels.MOTOR+_thermal_id-4)
        flame_time=0.
        _show_fire(true)
        g.sound.cue("warning")
        g._say("Пожар двигателя   /   Борт → Тушение")

func extinguish()->String:
    if not burning:return "Очагов огня нет"
    if _charges()==0:return "На борту нет системы тушения"
    if extinguishers<=0:return "Нужна заправка огнетушителя"
    extinguishers-=1
    burning=false
    _show_fire(false)
    flame_time=0.
    _note("Пожар потушен · нужен ремонт",Panels.MOTOR+_thermal_id-4)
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
    _propulsion()
    var imbalance:float=(panels.x-panels.y)*.105
    var jam_effect:float=0.
    for i in 2:
        if spar.jam[i]<=1.:jam_effect+=spar.jam[i]*.12
    var impact:float=1. if cfg.realism>0 else .79
    p.wing_bias=clampf((g.condition.integrity[1]-g.condition.integrity[2])*.0016,-.13,.13) if _breakage or g.condition.effects else 0.
    p.wing_bias+=(spar.roll_bias+jam_effect+imbalance)*impact+manual_trim*.22
    p.panel_lift=lerpf(1.,spar.lift,impact)
    p.roll_authority=spar.response
    p.pitch_authority=(.22 if spar.lost(Sections.TAIL) else lerpf(.55,1.,g.condition.integrity[3]*.01))
    p.yaw_authority=p.pitch_authority
    if d.mode==0:p.mass_ratio=1.+(.065*(d.fuel-.55) if d.custom_fuel else 0.)
    p.mass_ratio+=auxiliary*.13+(.03 if _external else 0.)
    p.bolt_drag=(.88 if _external else .0)+maxf(0.,1.-h)*.92
    var rack:int=g.craft.wing.count if g.craft.wing else 0
    var field=g.arena if g.arena else g.sector
    var stores:float=.008*rack
    var loss:float=.075*rack
    if field and field.capacity>0:
        stores+=float([.009,.017,.088][field.fab])*field.stock
        loss+=float([.081,.17,.48][field.fab])*field.stock
    if g.get("recovery") and not field:
        var load:Vector2i=g.recovery.moment.load
        if load.x>=0:
            stores+=float([.009,.017,.088][load.x])*load.y
            loss+=float([.081,.17,.48][load.x])*load.y
    if p.is_rotor() and g.comet_view:
        stores+=.0015*g.comet_view.remaining
        loss+=.006*g.comet_view.remaining
    p.mass_ratio+=stores
    p.bolt_drag+=loss
    p.turn_cost=[1.,1.16,1.31][cfg.realism]
    p.gear_failure=gear_fault or (damaged_leg!=0 and p.gear>.68)
    if gear_fault:
        g.gear_down=false
        p.gear=0.
    if flap_fault:
        g.flap_down=false
        p.flap=0.

func _stress(dt:float):
    if not _breakage:return
    structural_load(dt,g.sortie.live.crew.load_g)
    if not Fleet.retractable(_id):return
    var margin:=1.+_airframe*.045
    _fast_gear=move_toward(_fast_gear,3. if p.gear>.49 and p.speed>p.takeoff_speed*2.85*margin else 0.,dt)
    _fast_flap=move_toward(_fast_flap,3. if p.flap>.54 and p.speed>p.takeoff_speed*2.49*margin else 0.,dt)
    if _fast_gear>=2.45 and not gear_fault:
        gear_fault=true
        damaged_leg=7
        locks=0
        _note("Срыв стоек при разгоне",Panels.LEG,true)
        g.condition.mark(6,100.,"Срыв шасси")
        g._say("Шасси повреждены   /   аварийная посадка")
    elif _fast_flap>=1.97 and not flap_fault:
        flap_fault=true
        spar.stuck=Vector2.ZERO
        panels=Vector2.ZERO
        _note("Срыв закрылков",Panels.FLAP,true)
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
    extinguishers=_charges()
    flame_time=0.
    seal=0.
    leak=0.
    if _external:auxiliary=minf(.32,auxiliary+dt*(.05+_tech*.014))
    if parts[4]>60.:_jammed=false
    if g.sortie.live.rig.chute_spent and _restore>=4.:g.sortie.live.rig.chute_spent=false
    if _restore>=6.-_tech*.9:
        if gear_fault or damaged_leg or jammed_gear or released:
            g.gear_down=true
            p.gear_failure=false
            p.skidding=false
            g.condition.integrity[6]=100.
        if _fixing or spar.total or spar.detached or jammed_gear or damaged_leg or _motor_out:
            restore()
        gear_fault=false
        flap_fault=false
    if _repair and parts.min()>=100. and not gear_fault and not flap_fault:
        g._say("Бортовые системы восстановлены")
        _repair=false

func tick(dt:float):
    _mark_time=maxf(0.,_mark_time-dt)
    if not _was_ground and not p.airborne and not p.crashed:
        if spar.detached or gear_fault or jammed_gear or _motor_out or spar.total>=2 or g.sortie.live.support.priority:
            g.sortie.live.logbook.emergency_landings+=1
            _note("Аварийная посадка",Panels.LEG)
    _was_ground=not p.airborne
    if _fuel_trace and _fuel_trace.emitting!=(leak>0. and p.airborne):_fuel_trace.emitting=leak>0. and p.airborne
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
                g.condition.mark(_thermal_id,100.,"Пожар")
                _note("Двигатель остановлен",Panels.MOTOR+_thermal_id-4,true)
                g._say("Повреждение двигателя   /   мощность снижена")
        if leak>0.:
            d.fuel=maxf(0.,d.fuel-dt*leak)
            if seal>0.:
                seal-=dt
                if seal<=0.:
                    leak=0.
                    _fuel_trace.emitting=false
                    g._say("Бак загерметизирован")
    if not p.airborne and p.speed<.35 and g.throttle<.05 and g._at_base(p.position):
        _ground_service(dt)
    else:
        _restore=0.
        _repair=false
    _old_fuel=d.fuel

func _charges()->int:
    return 0 if _id in [2,6,7,9] else 2 if _id in [3,4,15,16] else 1

func _note(title:String,part:int,loss:=false):
    if not g.sortie.live:return
    var logbook=g.sortie.live.logbook
    var at:Vector3=spar.last_local if spar.last==part else Vector3.ZERO
    var hit:=int(_cause[part])
    if not hit and part<2:hit=_cause[2+part]
    _cause[part]=logbook.add(title,logbook.LOSS if loss else logbook.SYSTEM,part,at,-1,hit)

func strike(part:int,amount:float,local:Vector3):
    if part<0 or part>=Panels.LABELS.size():return
    var strength:=amount*(1.-_airframe*.036)
    var jam:=spar.jam
    var stuck:=spar.stuck
    var logbook=g.sortie.live.logbook
    _cause[part]=logbook.add("Попадание · "+Panels.LABELS[part],logbook.HIT,part,local)
    spar.mark(part,strength,local,g.sticks.x,panels)
    _fixing=true
    var i:=part%2
    if part<Panels.FIN:
        g.condition.mark(i+1,strength*.34,"Пробоина")
        if jam!=spar.jam or stuck!=spar.stuck:
            var reason:="Заклинил %s %s"%[("правый" if i else "левый"),("элерон" if jam!=spar.jam else "закрылок")]
            _note(reason,part)
            g._say(reason)
    elif part==Panels.FIN:g.condition.mark(3,strength*.68,"Оперение")
    elif part==Panels.WINDOW:
        g.condition.cracked=true
        mark(3,strength*.8)
        _note("Трещина фонаря",part)
    elif part in [Panels.MOTOR,Panels.MOTOR+1]:
        g.condition.mark(4+i,strength,"Двигатель")
    elif part==Panels.LEG:
        g.condition.mark(6,strength,"Шасси")
        if spar.wear[part]>=57. and Fleet.retractable(_id):
            var leg:=2 if local.z<-.4 else int(local.x>0.)
            damaged_leg|=1<<leg
            locks&=~damaged_leg
            _note(["Сломана левая стойка","Сломана правая стойка","Сломана носовая стойка"][leg],part,true)
    elif part==Panels.DISH:
        if spar.wear[part]>=64.:
            _note("РЛС вышла из строя",part)
            g.sortie.live.tracking=null
    elif part==Panels.TANK:mark(0,strength*.84)
    elif part==Panels.SERVO:mark(1,strength*.88)
    elif part==Panels.RADIO:mark(2,strength*.88)
    elif part==Panels.BUS:mark(4,strength*.88)
    _cut()

func _cut():
    var part:=spar.pending()
    while part!=0:
        var zone:=Panels.FIN if part==Sections.TAIL else part-1
        spar.sever(part)
        g.sortie.live.sections.detach(p,part,p.velocity)
        if part==Sections.TAIL:g.condition.mark(3,100.,"Отрыв")
        else:
            var id:=1+zone%2
            g.condition.mark(id,maxf(0.,g.condition.integrity[id]-(0. if part>=Sections.INNER else 42.)),"Отрыв")
        var message:=spar.diagnosis()
        _note(message,zone,true)
        _fixing=true
        g.sound.cue("hit",.82)
        g._say(message+"   /   проверь борт")
        part=spar.pending()
    var bent:=spar.bend_mask()
    if bent or p.get_meta("bent",0):
        var change:int=g.sortie.live.sections.bend(p,bent)
        for side in 2:
            if not (change&(1<<side)):continue
            var where:=side if spar.wear[side]>=51. else Panels.ROOT+side
            var warning:="Надлом %s крыла"%("правого" if side else "левого")
            _note(warning,where)
            g._say(warning+"   ·   Снизь перегрузку")

func structural_load(dt:float,load_g:float):
    if not p.airborne or p.is_rotor() or p.speed<.65*p.takeoff_speed:return
    var limit_g:float=tuned.load_limit
    for i in 4:_loads[i]=spar.wear[i]
    _loads[4]=spar.wear[Panels.FIN]
    spar.load_step(dt,clampf(load_g,-18.,25.),limit_g,g.sticks.x)
    for k in 5:
        var zone:=k if k<4 else Panels.FIN
        if _loads[k]>=spar.wear[zone]:continue
        var i:=zone%2
        _note("Перегрузка %.1f G · "%load_g+Panels.LABELS[zone],zone)
        g.condition.mark(i+1 if k<4 else 3,14.,"Перегрузка")
        if k<4 and spar.jam[i]>1. and spar.wear[zone]>46.:
            spar.jam[i]=g.sticks.x
            spar.refresh()
            _note(spar.diagnosis(),zone)
        _fixing=true
    _cut()

func radar_on()->bool:
    return not _jammed and spar.wear[Panels.DISH]<64.

func _propulsion():
    var l:float=g.condition.integrity[4]
    var r:float=g.condition.integrity[5] if Panels.twin(_id) else l
    var a:=smoothstep(0.,78.,l)
    var b:=smoothstep(0.,78.,r)
    var off:=(1 if l<=0. else 0)|(2 if r<=0. and Panels.twin(_id) else 0)
    if off!=_motor_out:
        _motor_out=off
        if off:
            var which:="Остановлен двигатель"
            if Panels.twin(_id):which=["","Отказ левого двигателя","Отказ правого двигателя","Оба двигателя остановлены"][off]
            _note(which,Panels.MOTOR+int(off==2),true)
            g._say(which)
        g.craft.engine_out=off
    p.asymmetry=(a-b)*(.13 if cfg.realism==0 else .21)
    # A running engine still turns the compressor at idle. A stopped one
    # supplies no thrust, even if the throttle lever is fully forward.
    p.engine_ceiling=minf(p.engine_ceiling,(a+b)*.5)
    if a+b<=.0001:p.fuel_power=false

func hydraulics(dt:float,command:Vector2)->Vector2:
    var strength:=clampf(parts[1]/100.,0.,1.)
    if strength>.97:
        _stick=command
        return command
    var gain:=.18 if cfg.realism==0 else 0.
    _stick=_stick.move_toward(command,(gain+strength*strength*10.)*dt)
    return _stick*(.45+.55*strength)

func move_parts(dt:float):
    if not _ready:
        panels=Vector2.ONE*p.flap
        _ready=true
    var rate:=smoothstep(0.,96.,parts[1])
    if not Fleet.retractable(_id):
        p.gear=1.
    elif gear_fault:
        p.gear=0.
    elif released:
        g.gear_down=true
        p.gear=move_toward(p.gear,1.,dt/4.)
    elif not jammed_gear:
        p.gear=move_toward(p.gear,float(g.gear_down),dt*rate/2.2)
    if p.gear>=.985:locks=7&~damaged_leg
    elif p.gear<.94:locks=0
    var target:=float(g.flap_down)
    for i in 2:
        if flap_fault or spar.missing(i):panels[i]=0.
        elif spar.stuck[i]>=0.:panels[i]=spar.stuck[i]
        else:panels[i]=move_toward(panels[i],target,dt*rate/1.35)
    p.flap=(panels.x+panels.y)*.5
    g.craft.panel_flaps=panels
    g.craft.aileron_hold=spar.jam
    g.craft.leg_loss=damaged_leg

func gravity_release()->String:
    if not Fleet.retractable(_id):return "Шасси не убираются"
    if gear_fault:return "Стойки сорваны"
    if released:return "Выпуск включён до обслуживания"
    if p.gear>=.985:return "Шасси уже выпущены" if locks==7 else "Не все стойки на замках"
    if p.speed>p.takeoff_speed*2.85:return "Сначала снизь скорость"
    released=true
    g.gear_down=true
    _fixing=true
    _note("Резервный выпуск шасси",Panels.LEG)
    return "Резервный выпуск · 4 с"

func adjust(step:int):
    manual_trim=clampf(manual_trim+.1*step,-1.,1.) if step else 0.

func degrees(side:int)->int:
    var angle:=24. if Fleet.flanker(_id) else 32. if _id==0 else 30. if _id==1 else 28.65 if _id in [5,6,7,8,9,10] else 21.83 if _id>=13 else 0.
    return roundi(panels[side]*angle)

func fuel_time()->int:
    var extra:=leak+(.004 if burning else 0.)
    var d=g.dynamics
    var burn:float=d.burn_rate if d.burn_rate>0. else 1./d._forecast if d._forecast>0. else 0.
    return maxi(0,roundi((d.fuel+auxiliary)/(extra+burn))) if burn+extra>.0000001 else -1

func restore():
    var evidence=g.sortie.live.logbook
    if spar.total or spar.detached or _fixing or _motor_out:
        evidence.repairs+=1
        evidence.last_repair=evidence.add("Ремонт на аэродроме",evidence.FIELD)
    g.sortie.live.sections.restore(p)
    spar.reset(_id)
    damaged_leg=0
    jammed_gear=false
    released=false
    _motor_out=0
    _fixing=false
    _fuel_trace.emitting=false
    g.craft.engine_out=0
    g.craft.leg_loss=0
    g.craft.aileron_hold=spar.jam
    g.craft.panel_flaps=Vector2.ONE*p.flap
    p.gear_failure=false
    g.condition.integrity.fill(100.)
    g.condition.cracked=false
    manual_trim=0.
    panels=Vector2.ONE*p.flap
    _cause.fill(0)
    locks=7 if p.gear>=.985 else 0
