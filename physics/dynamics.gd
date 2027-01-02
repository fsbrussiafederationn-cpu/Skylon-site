extends Node3D
## Air, wheels and fuel for the game. These are deliberately forgiving game
## curves, not performance or operating data for any real aircraft.
const Effects = preload("res://physics/wake.gd")
const Deck=preload("res://sortie/carrier.gd")
# Per weather slot: mean flow, wind "to" angle, turbulent energy, grip loss.
const AIR := [Vector4(0.,0.,0.,0.),Vector4(3.2,.98,.14,.01),
    Vector4(5.,2.34,.26,.02),Vector4(1.7,-.53,.1,.02),
    Vector4(1.3,-1.62,.08,.23),Vector4(6.,-.27,.43,.09),
    Vector4(8.9,1.31,.64,.34),Vector4(14.2,2.1,1.,.43),
    Vector4(7.,-1.11,.48,.48),Vector4(4.,.23,.18,.01)]
# Air temperature offset of each landscape; normalized payload and economy.
const REGION_HEAT := [0.,-.83,1.,.47,.15]
const LOAD := [.17,.14,.085]
const ENDURANCE := [635.,560.,880.]
const BRAKE_DIVE := [.048,.038,.061]
const SPRING := [19.,22.,15.]
var mode:=0
var wind:=Vector3.ZERO
var fuel:=1.0
var refueling:=false
var custom_fuel:=false
var _has_flown:=false
var ground_speed:=0.
var mach:=0.
var touchdown_rate:=0.
var touchdown_score:=0
var last_strip:=-1
# Surface 0 is also used by the wheel model for a level carrier deck.
# Freeze its reference frame at contact for scoring and the entire roll.
var deck_landing:=false
var _roll_origin:=Vector2.ZERO
var compression:=0.
var legs:=Vector3.ZERO
const Struts=preload("res://physics/suspension.gd")
const Tracks=preload("res://physics/traces.gd")
var _rubber=Tracks.new()
var _bounce:=0.
var _bounce_v:=0.
var _contact_age:=0.
var _contact_delays:=Vector3.ZERO
var _ground_sample:=0.
var _relief_at_legs:=Vector3.ZERO
var _deviation:=Vector3.ZERO
var _skid_distance:=0.
var wear:=0.
var rolling_shake:=0.
var roll_map:=PackedVector2Array()
var _roll_distance:=0.
var wakes:=preload("res://physics/vortices.gd").new()
var _wake_age:=0.
var _wake_wave:=0.
var _wake_sign:=0.
var _wake_cooldown:=0.
var _wake_sample:=0.
var _wing:Array=[]
var _traffic:Array=[]
var buffeting:=0.
var air_temp:=0.
var burn_rate:=0.
var sound_speed:=335.
var supersonic:=false
var landed:=false
var _g
var _p
var _k:=0
var _power:=0.
var _weather:=Vector4.ZERO
var _wet:=0.
var _time:=0.
var _still:=0.
var _pre_speed:=0.
var _pre_vy:=0.
var _pre_bank:=0.
var _cross:=0.
var _slope:=Vector2.ZERO
var _updraft:=0.
var _terrain_due:=0.
var _shock:=0.
var _dive:=0.
var _spring_v:=0.
var _rebound:=0.
var _shape:=0.
var _wave:Effects
var _reserve:=0
var _prev_air:=false
var _has_wheels:=false
var _body_rest:=Transform3D.IDENTITY
var _forecast:=0.

func setup(g):
    _g=g
    _p=g.player
    _k=g.kind
    mode=clampi(g.simulation,0,2) if g.free_flight and not g.slalom and g.mission<0 else 0
    if g is Node and g.get("sortie") and g.sortie.active.get("realism",0)>0:
        mode=g.sortie.active.realism
    _power=[0.,.42,1.][mode]
    _p.strips.assign(g.region_world.strips)
    if g.has_method("_ground"):_p.sample_ground=Callable(g,"_ground")
    _p.environment_gain=_power
    _weather=AIR[g.weather]
    _wet=_weather.w
    _prev_air=_p.airborne
    ground_speed=_p.velocity.length()
    if g is Node:
        if is_instance_valid(g.traffic):_traffic=g.traffic.bots
        if is_instance_valid(g.formation):_wing=g.formation.members
    if g is Node and g.has_method("vehicle_id"):wakes.setup(g)
    _body_rest=g.craft.transform
    _has_wheels=g.craft.has_method("roll_wheels") and not g.craft._parts.is_empty()
    _wave=Effects.new()
    add_child(_wave)
    _wave.setup(g)
    _atmosphere(0.)
    _mass()
    mach=_p.speed/sound_speed

func before(dt:float):
    if dt<=0.:return
    _time+=dt
    _wind_shadow(dt)
    landed=false
    _prev_air=_p.airborne
    _pre_speed=_p.speed
    _pre_vy=_p.velocity.y
    _pre_bank=_p.roll
    if mode>0:
        _atmosphere(dt)
        _mass()
        _p.fuel_power=fuel>0.
        _p.mach_drag=.44*_power*smoothstep(.82,.98,mach)*(1.-smoothstep(1.02,1.14,mach))

func _wind_shadow(dt:float):
    # A finite trail in the local frame of an ambient plane. Broad wake
    # rolls in opposite directions on each side, fading after one crossing.
    _wake_age=maxf(0.,_wake_age-dt)
    _wake_cooldown=maxf(0.,_wake_cooldown-dt)
    _wake_sample-=dt
    wakes.update(dt,_p.position,_p.airborne and _wake_cooldown<=0.,wind)
    if wakes.strength>.06:
        _wake_age=.88
        _wake_cooldown=1.5
        _wake_sign=wakes.side
        _wake_wave=wakes.strength
    if _p.airborne and _wake_sample<=0. and _wake_cooldown<=0.:
        _wake_sample=.05
        for group in [_wing,_traffic]:
            for a in group:
                if not is_instance_valid(a) or not a.visible or a.get_meta("round_hp",3)<=0:continue
                var delta:Vector3=_p.position-a.position
                if delta.length_squared()>360.*360.:continue
                var local:Vector3=a.basis.transposed()*delta
                if local.z<15. or local.z>350.:continue
                var d:=Vector2(local.x,local.y+local.z*.018).length()
                if d>=20.+.015*local.z:continue
                _wake_age=.88
                _wake_cooldown=1.5
                _wake_sign=1. if local.x>0. else -1.
                _wake_wave=wakes.intensity*(1.-smoothstep(80.,390.,local.z))*(1.-smoothstep(3.,27.,d))
                break
            if _wake_age>0.:break
    _p.wake=Vector3.ZERO
    if _wake_age>0. and _p.airborne:
        var t:=.88-_wake_age
        var amplitude:=sin(t*PI/.88)*_wake_wave
        _p.wake=Vector3(.048*sin(t*16.),0.,_wake_sign*.17*sin(t*8.))*amplitude

func _mass():
    # Baseline is just over half a tank. Total mass drops as fuel is burned.
    _p.mass_ratio=1.+LOAD[_k]*(fuel-.55)*_power

func _atmosphere(dt:float):
    var at:Vector3=_p.position
    var elevation:=maxf(0.,at.y)
    var agl:float=maxf(0.,_g.altitude)
    var temp:float=REGION_HEAT[_g.region]
    _weather=_weather.lerp(AIR[_g.weather],1.-exp(-dt*1.35))
    # A wet surface stays slippery for a while after the cloud has passed.
    var amount:float=_weather.w
    if _g.weather in [6,7] and _g is Node and is_instance_valid(_g.get("climate")) and _g.climate.has_method("rain_at"):
        amount*=_g.climate.rain_at(_p.position)
    _wet=move_toward(_wet,amount,dt*(.12 if _wet<amount else .022))
    var daylight:=sin(_time*TAU/240.) if _g.weather==9 else 0.
    air_temp=temp+.18*daylight
    sound_speed=335.+air_temp*8.-38.*smoothstep(0.,11500.,elevation)
    _p.atmosphere=1.-.065*air_temp*_power
    _p.grip=1.-_wet*_power*smoothstep(0.,28.,_p.speed)
    # Assisted clear skies are intentionally calm for practice/old records.
    if mode==0 or (_weather.x<.025 and _weather.z<.015 and mode==1):
        wind=Vector3.ZERO
        _cross=0.
        _p.wind=wind
        _p.disturbance=Vector3.ZERO
        buffeting=0.
        return
    var far:=smoothstep(5.,600.,agl)
    var upper:=smoothstep(1600.,7300.,elevation)
    var turn:=_weather.y+.39*upper+.29*daylight+.22*sin(_time*.038)
    var along:=Vector2.from_angle(turn)
    var across:=Vector2(-along.y,along.x)
    var phase:=_time+at.x*.0021+at.z*.0032
    # Long rolling gusts crossed with short local eddies. The same coordinates
    # and the same sim time yield the same wind at any render frame rate.
    var gust:=sin(phase*.85)*.61+cos(phase*1.17)*.39
    var curl:=sin(_time*3.1+at.z*.018)*.55+cos(_time*1.93-at.x*.019)*.45
    var energy:=maxf(_weather.z,.08 if mode==2 else 0.)
    var jet_stream:=upper*(1.9+3.4*energy)
    var strength:=maxf(_weather.x,1.8 if mode==2 else 0.)*(.54+.46*far)
    var vec:=along*(strength+gust*3.35*energy+jet_stream)+across*curl*energy*2.7
    _terrain_due-=dt
    if _terrain_due<=0.:
        _terrain_due=.24
        _relief(at,along)
    var thermal:=_updraft*(.65+.35*sin(_time*.37))*(1.-smoothstep(700.,2100.,agl))
    var slope:=_slope.dot(along)*strength*.6*(1.-smoothstep(160.,1100.,agl))
    var cloud:=smoothstep(900.,1550.,elevation)*(1.-smoothstep(2900.,4150.,elevation))
    var air_gate:=smoothstep(3.,68.,agl)
    var cold_cell:=smoothstep(.77,1.,energy)*smoothstep(.65,.97,-sin(phase*.39))
    var climb:float=(thermal+slope+(gust+curl)*energy*(1.1+cloud*.95)-cold_cell*3.8)*air_gate
    var goal:=Vector3(vec.x,clampf(climb,-6.,5.),vec.y)*_power
    wind=wind.lerp(goal,1.-exp(-dt*2.3)) if dt>0. else goal
    _p.wind=wind
    _cross=wind.dot(_p.basis.x)
    var shake:float=air_gate*_power*energy*(.35+.48*cloud+.23*absf(_slope.dot(along)))
    buffeting=shake
    var pulse:=smoothstep(.88,.995,mach)*(1.-smoothstep(1.01,1.11,mach))
    var speed_noise:=_power*.008*pulse*sin(_time*47.)
    var rough:=Vector3(curl*.014+.006*sin(phase*4.1),gust*.012,sin(phase*5.7)*.043)
    _p.disturbance=rough*shake+Vector3(speed_noise,.0,speed_noise*.5)
    if _p.stability_assist and not _p.acro:_p.disturbance*=.55

func _relief(p:Vector3,flow:Vector2):
    # Sparse terrain reads are enough for a broad rising current over a slope.
    var map=_g.ground_map
    _slope=Vector2.ZERO
    _updraft=0.
    if _g.altitude>2110.:return
    var x:=p.x
    var z:=p.z
    var rise:float=map.ground_height(x+flow.x*72.,z+flow.y*72.)-map.ground_height(x-flow.x*72.,z-flow.y*72.)
    _slope=flow*clampf(rise/144.,-.75,.75)
    var h:float=map.ground_height(x,z)
    if h< -11.:
        # Shore contrast in cold regions. A narrow moist plume lifts the
        # plane where colder air flows off terrain above open water.
        if air_temp<.1:
            var shore:float=map.ground_height(x-260.*flow.x,z-260.*flow.y)
            var gradient:=clampf(.20-air_temp,0.,1.3)
            _updraft=gradient*2.85*smoothstep(-10.,25.,shore)
        return
    if h<0. or _g.weather in [3,6,7,8]:return
    var warm_spot:=smoothstep(.04,.94,sin(x*.002+z*.0005)*cos(z*.0019))
    _updraft=warm_spot*clampf(1.+air_temp,.12,2.)*.86

func _fuel_tick(dt:float):
    refueling=false
    burn_rate=0.
    var idle:bool=not _p.airborne and ground_speed<.28 and _g.throttle<.05 and _p.strip_index(_p.position)>=0
    if _p.airborne:_has_flown=true
    if idle and fuel<1. and (not custom_fuel or _has_flown):
        _still+=dt
        if _still>=2.:
            refueling=true
            fuel=minf(1.,fuel+dt*.115)
            _reserve=0
            if fuel>=1.:
                refueling=false
                _still=0.
                _g._say("Заправка завершена")
        return
    _still=0.
    if (mode==0 and not custom_fuel) or fuel<=0. or idle:return
    var power:float=_p.engine
    var mixture:=.044+.52*power+.436*power*power*power
    var endurance:float=ENDURANCE[_k]*[2.15,1.62,1.][mode]
    if _g.get("escort"):endurance*=4.5
    elif _g.get("range_mode"):endurance*=4.0
    if not _p._fixed_gear:mixture*=1.+smoothstep(.88,1.,power)*.62
    burn_rate=mixture/endurance
    fuel=maxf(0.,fuel-dt*burn_rate)
    if power>.05:_forecast=lerpf(_forecast,1./burn_rate,1.-exp(-dt*.9)) if _forecast>0. else 1./burn_rate
    var stage:=3 if fuel<=0. else 2 if fuel<=.08 else 1 if fuel<=.20 else 0
    if stage>_reserve:
        _reserve=stage
        _g._say(["","Топливо 20%   /   Возвращайся на ВПП","Резерв 8%   /   Нужна посадка","Бак пуст   /   Планирование"][stage])

func after(dt:float):
    if dt<=0. or _p.crashed:return
    ground_speed=Vector2(_p.velocity.x,_p.velocity.z).length()
    mach=_p.speed/sound_speed
    _fuel_tick(dt)
    landed=_prev_air and not _p.airborne
    if landed:
        touchdown_rate=maxf(0.,-_pre_vy)
        last_strip=_p.strip_index(_p.position)
        deck_landing=_p.deck_mode and Deck.on_deck(_p.position)
        _roll_origin=Vector2.ZERO
        if deck_landing:_roll_origin=Vector2(Deck.PLAN.x+Deck.STRIP,Deck.PLAN.z)
        elif last_strip>0:_roll_origin=_p.strips[last_strip-1]
        var lateral:=absf(_p.position.x-_roll_origin.x) if last_strip>=0 else 0.
        touchdown_score=roundi(clampf(100.-maxf(0.,touchdown_rate-1.)*7.5-lateral*.62-absf(_pre_bank)*68.,0.,100.))
        _spring_v=minf(5.2,.42+.58*touchdown_rate)
        _rebound=clampf(-_pre_bank,-.12,.12)
        _contact_age=0.
        # At first contact the higher wheel still has 2 × track half-width
        # × sin(bank) left to settle. Incorporate vertical speed but leave a
        # slight delay for suspension damping even at a hard touchdown.
        var span:=float([2.8,5.06,1.98][_k])
        var lag:=minf(.23,absf(sin(_pre_bank))*(.9+span/maxf(2.6,.68*touchdown_rate)))
        _contact_delays=Vector3(maxf(lag*signf(_pre_bank),0.),maxf(-lag*signf(_pre_bank),0.),maxf(.045,_p.pitch*.82))
        _skid_distance=clampf(4.+touchdown_rate*2.,4.,17.) if _wet<.12 else 0.
        if touchdown_rate>4.5:_bounce_v=clampf((touchdown_rate-4.5)*.49,0.,1.9)
        _roll_distance=0.
        roll_map.clear()
        _roll_sample()
        _rubber.split()
        _wave.touchdown(_p,wind,touchdown_rate,1. if _p.afloat else _wet)
    if _p.airborne and mach>=1.0 and not supersonic:
        supersonic=true
        _shock=1.
        _wave.crossed(_p.position,sound_speed)
        _g._say("Звуковой барьер")
    if mach<.948:supersonic=false
    _shock=maxf(0.,_shock-dt*1.65)
    _contact(dt)
    _motion(dt)
    _wave.update_effects(_p,wind,dt,_shock,1. if _p.afloat else _wet,_cross)

func _roll_sample():
    if last_strip<0:return
    var at:=Vector2(_p.position.x,_p.position.z)-_roll_origin
    if roll_map.is_empty() or roll_map[-1].distance_squared_to(at)>4.:
        roll_map.append(at)

func _contact(dt:float):
    rolling_shake=0.
    if _p.airborne:
        _bounce=0.
        _bounce_v=0.
        _deviation=Vector3.ZERO
        _relief_at_legs=Vector3.ZERO
        _rubber.split()
        return
    _ground_sample-=dt
    _contact_age+=dt
    if _ground_sample<=0.:
        _ground_sample=.055
        var w:=float([1.4,2.53,.99][_k])
        var z:=float([2.19,2.57,-2.2][_k])
        var anchors:=[Vector3(-w,0,z),Vector3(w,0,z),Vector3(0,0,2.86 if _k==2 else -3.4)]
        for idx in 3:
            var point:Vector3=_p.position+_p.basis*anchors[idx]
            var ground:float
            if _p.afloat:ground=_p.WATER_LEVEL
            elif _p.deck_mode and Deck.on_deck(point):ground=Deck.PLAN.y
            else:ground=.12 if _p.strip_index(point)>=0 else float(_g.ground_map.ground_height(point.x,point.z))
            _relief_at_legs[idx]=clampf(ground-_p.position.y,-.115,.115)
    _deviation=_deviation.lerp(_relief_at_legs,1.-exp(-dt*17.))
    var off:bool=_p.strip_index(_p.position)<0
    if _bounce>0. or _bounce_v>0.:
        _bounce_v-=dt*10.4
        _bounce=maxf(0.,_bounce+dt*_bounce_v)
        if _bounce==0.:
            _spring_v+=minf(1.6,-_bounce_v*.75)
            _bounce_v=0.
    rolling_shake=wear*smoothstep(1.,24.,ground_speed)*sin(_time*46.)*.034
    if last_strip>=0 and _roll_distance<3100. and ground_speed>.2:
        _roll_distance+=ground_speed*dt
        _roll_sample()
    var snow:bool=off and not _p.afloat and (_g.region==1 or _g.weather==8)
    if _bounce<.015 and (snow or (_skid_distance>0. and not off)):
        _rubber.runway(self,_p,_k,snow)
    else:_rubber.split()
    _skid_distance=maxf(0.,_skid_distance-dt*ground_speed)

func _motion(dt:float):
    var craft:Node3D=_g.craft
    if not _p.airborne:
        var omega:float=SPRING[_k]
        var decel:=clampf((_pre_speed-_p.speed)/dt*.04,0.,1.)
        var target:float=BRAKE_DIVE[_k]*decel*mode*.5
        _spring_v+=(omega*omega*(target-compression)-1.12*omega*_spring_v)*dt
        compression=clampf(compression+_spring_v*dt,-.025,.18)
        _dive=lerpf(_dive,target*.28,1.-exp(-dt*7.))
        _rebound*=exp(-dt*8.)
    else:
        _spring_v=0.
        compression=move_toward(compression,0.,dt*1.2)
        _rebound=0.
        _dive=0.
    if absf(compression)<.00001 and absf(_spring_v)<.00005 and absf(_dive)<.00001 and absf(_rebound)<.00001:
        compression=0.
        _spring_v=0.
        _dive=0.
        _rebound=0.
    var oscillation:=_power*smoothstep(.69,.98,mach)*.002+_shock*.007
    var shift:float=sin(_time*53.)*oscillation
    if compression==0. and _shape==0. and shift==0. and _dive==0. and _bounce==0. and rolling_shake==0. and _deviation.length_squared()<.000001 and legs.is_zero_approx():return
    var visual:=_body_rest
    var k:float=.75 if _k==2 else 1.
    _shape=absf(compression)+absf(shift)+absf(_dive)
    _shape+=absf(rolling_shake)+_bounce
    visual.origin.y+=_bounce+rolling_shake-compression*k
    visual.basis=visual.basis*Basis(Vector3.RIGHT,-_dive+shift)*Basis(Vector3.BACK,_rebound*.16)
    craft.transform=visual
    # Rebuild wheel transforms from actual travel. This avoids accumulating
    # changes and leaves each tyre at runway height while the body settles.
    var old:=legs
    legs=Vector3.ZERO
    if _p.gear>.98 and _has_wheels and not _p.airborne:
        var width:=float([1.4,2.53,.99][_k])
        var main_z:=float([2.19,2.57,-2.2][_k])
        var y:=compression*k-rolling_shake
        var tilt:=_rebound*.16*width
        legs=_deviation+Vector3(y-_dive*main_z+tilt,y-_dive*main_z-tilt,y+_dive*(3.4 if _k!=2 else -2.86))
        for i in 3:
            var wait:=maxf(0.,_contact_delays[i]-_contact_age)
            legs[i]=clampf(legs[i]+wait*.88,-.18,.25)
        Struts.pose(craft,legs)
    elif not old.is_zero_approx():
        Struts.pose(craft,Vector3.ZERO)

func landing_message()->String:
    var verb:="Мягкая посадка" if touchdown_rate<1.9 else "Касание" if touchdown_rate<4.2 else "Жёсткая посадка"
    if _p.afloat:return "Приводнение  ·  %.1f м/с"%touchdown_rate
    if deck_landing:return "Палуба  ·  %.1f м/с  ·  %d/100"%[touchdown_rate,touchdown_score]
    if last_strip<0:return "Грунт  ·  %s  %.1f м/с"%[verb,touchdown_rate]
    return "%s  %.1f м/с  ·  %d/100"%[verb,touchdown_rate,touchdown_score]

func info()->String:
    if refueling:return "Заправка  %d%%"%int(fuel*100)
    if mode==0:return ""
    if _p.afloat:return "На воде"
    if not _p.airborne and _p.strip_index(_p.position)<0:return "Грунт  ·  заправка на ВПП"
    if not _p.airborne and ground_speed<.28 and fuel<.995:return "Для заправки убери тягу" if _g.throttle>=.05 else "Заправка через %d с"%maxi(1,ceili(2.-_still))
    if fuel<=0.:return "Планирование  ·  бак пуст"
    if fuel<=.2 and _forecast>0. and _p.airborne:
        var reserve:=int(_forecast*fuel)
        return "Запас %d%%  ·  ~%d:%02d"%[ceili(fuel*100),reserve/60,reserve%60]
    var side:=("→" if _cross>0. else "←") if absf(_cross)>.7 else "·"
    return "%d%%   М %.2f   %s %d м/с"%[ceili(fuel*100),mach,side,roundi(wind.length())]

func restart():
    # Keep the weather sample and training fuel supplied by the preset, but
    # restart motion, shock, tyre history and damping from the same instant.
    _rubber.reset()
    if _g.craft.has_method("wheel_step"):_g.craft.tyres.reset()
    _bounce=0.
    _bounce_v=0.
    _contact_delays=Vector3.ZERO
    _deviation=Vector3.ZERO
    _relief_at_legs=Vector3.ZERO
    _contact_age=0.
    _ground_sample=0.
    _roll_distance=0.
    _skid_distance=0.
    _wake_age=0.
    _wake_cooldown=0.
    roll_map.clear()
    last_strip=-1
    deck_landing=false
    _roll_origin=Vector2.ZERO
    touchdown_score=0
    touchdown_rate=0.
    _reserve=0
    _still=0.
    _dive=0.
    _rebound=0.
    _spring_v=0.
    _shape=0.
    _shock=0.
    _terrain_due=0.
    _forecast=0.
    compression=0.
    legs=Vector3.ZERO
    landed=false
    refueling=false
    _prev_air=true
    _g.craft.transform=_body_rest
    Struts.pose(_g.craft,Vector3.ZERO)
    if _wave:
        _wave.queue_free()
    _wave=Effects.new()
    add_child(_wave)
    _wave.setup(_g)
    _p.wind=wind
    _p.fuel_power=fuel>0.
    _p.disturbance=Vector3.ZERO
    _p.wake=Vector3.ZERO
    _mass()
    var saved_wind:=wind
    _atmosphere(0.)
    wind=saved_wind
    _p.wind=wind
    mach=_p.speed/sound_speed
    supersonic=mach>=1.
