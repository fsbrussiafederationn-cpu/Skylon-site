extends AudioStreamPlayer
## One RI-65 receiver per flight. No audio queue survives the situation it describes.
## One bit and one re-arm time per alert keep the cost fixed at any frame rate.
const Bank=preload("res://sound/rita_bank.gd")
const Fleet=preload("res://fleet/catalog.gd")
const PILOT=preload("res://sound/audio.gd").Channel.PILOT
const PERIOD:=.1
# Game tank equivalents, kg. The physics model and saves keep fractions.
const TANK_KG:=[6100.,10300.,420.,1120.,1450.,930.,550.,420.,810.,320.,740.,9400.,11500.,7300.,2750.,6300.,5270.]
const LOW_HIGH:=[
    ["Missile12OClockLow","Missile12OClockHigh"],
    ["Missile3OClockLow","Missile3OClockHigh"],
    ["Missile6OClockLow","Missile6OClockHigh"],
    ["Missile9OClockLow","Missile9OClockHigh"]]
const NEAR_GROUND:=["PullUp","PullUp","Climb","Climb"]
const DESCENT:=["PullUp","Climb"]
const CROSSED:=[1500.,800.,500.]
const FUEL_LINES:=["Fuel1500","Fuel800","Fuel500"]
enum Alert { HEIGHT,INBOUND,FIRE,THRUST,LOCK,LOAD,ANGLE,COMBINED,SLOW,POWER,FAST,REDUCE,
    RETURN,QUANTITY,AUTO,PANEL,CONTROL,HYDRAULICS,SYSTEM,OPTICS,RADAR,HELMET,RECEIVER,
    ELECTRIC,EMPTY,COUNT }
var current:=""
var event:=-1
var _grade:=0
var _next:=PackedFloat32Array()
var _spoken:=0
var _present:=0
var _best:=-1
var _line:=""
var _priority:=0
var _repeat:=0.
var _now:=0.
var _sample:=0.
var _pause_until:=0.
var _air_time:=0.
var _previous:=Vector3.ZERO
var _specific_g:=1.
var _tracking:=false
var _incoming:=false
var _near:=false
var _slow_low:=false
var _safe_landing:=false
var _high_alpha:=0.
var _high_g:=0.
var _locked:=-1
var _fire_side:=-1
var _auto:=false
var _auto_fail:=false
var _kg:=-1.
var _fuel_index:=-1
var _fuel_until:=0.
var _return:=false
var _optical:=false
var _stage:=0
var _sequence:Array=[]
var _live:=false

func setup(g):
    bus=g.sound._buses[PILOT]
    _next.resize(Alert.COUNT)
    _previous=g.player.velocity
    _air_time=8. if g.player.airborne else 0.
    _kg=_weight(g)
    _tracking=g.player.airborne
    _auto=_holding(g)
    max_polyphony=1
    volume_db=-4.5

func busy()->bool:
    return event>=0 or _now<_pause_until

func _end():
    if playing:stop()
    current=""
    event=-1
    _stage=0
    _grade=0

func silence(g):
    if event>=0:
        _spoken&=~(1<<event)
        _next[event]=0.
    _end()
    _live=false
    _near=false
    _slow_low=false
    _auto_fail=false
    _tracking=false
    _incoming=false
    _specific_g=1.
    _high_alpha=0.
    _high_g=0.
    _fuel_index=-1
    _return=false
    _locked=-1
    _pause_until=0.
    _sample=0.
    _kg=_weight(g)
    _auto=_holding(g)
    _present=0
    if not g.player.airborne:
        _air_time=0.
        _spoken=0
        _next.fill(0.)

func _holding(g)->bool:
    return g.escort!=null and g.escort.following or g.player.is_rotor() and g.player.rotor.hold

func _weight(g)->float:
    var spare:float=g.sortie.live.health.auxiliary if g.sortie.live else 0.
    return TANK_KG[g.vehicle_id()]*(g.dynamics.fuel+spare)

func _offer(id:int,voice:String,priority:int,every:=0.):
    var bit:=1<<id
    _present|=bit
    if priority<=_priority or id==event or _next[id]>_now:return
    if every==0. and _spoken&bit:return
    _best=id
    _priority=priority
    _line=voice
    _repeat=every

func _speak(line:String):
    current=line
    stream=Bank.CLIPS[line]
    play()

func _choose():
    _spoken&=_present
    # Cancel an obsolete command, even in the middle of a four-part warning.
    if event>=0:
        if not (_present&(1<<event)) and event in [Alert.HEIGHT,Alert.INBOUND,Alert.LOCK,Alert.FIRE,Alert.THRUST,Alert.AUTO,Alert.POWER,Alert.REDUCE]:
            _end()
        elif _priority>=85 and _priority>_grade:
            # An interrupted emergency is eligible again when the higher
            # priority call has ended, but only if it is still happening.
            if _grade>=85:
                _next[event]=_now+1.
                _spoken&=~(1<<event)
            _end()
        elif playing:return
        elif event==Alert.HEIGHT and _stage+1<_sequence.size() and _near:
            _stage+=1
            _speak(_sequence[_stage])
            return
        else:
            _end()
            _pause_until=_now+.35
    if _best<0 or (_now<_pause_until and _priority<85):return
    event=_best
    _grade=_priority
    _spoken|=1<<event
    _next[event]=_now+(_repeat if _repeat>0. else 4.)
    if event==Alert.HEIGHT:
        _sequence=NEAR_GROUND if _slow_low else DESCENT
        _line=_sequence[0]
    _speak(_line)

# Calculated once per physics step even with a hidden HUD and in slow lessons.
func motion(p,dt:float):
    if not p.airborne or dt<=0.:
        _tracking=false
        _specific_g=1.
        return
    if _tracking:
        var n:=((Vector3(p.velocity)-_previous)/(dt*9.81)+Vector3.UP).dot(p.basis.y)
        _specific_g=lerpf(_specific_g,clampf(n,-12.,14.),1.-exp(-dt*9.))
    _previous=p.velocity
    _tracking=true

func _height(g,elapsed:float,vertical:bool):
    var p=g.player
    var vy:float=p.velocity.y
    var h:float=g.altitude
    var rotate:float=p.takeoff_speed
    var approach:bool=p.gear>.96 and (p.near_runway(p.position) or p.strip_index(p.position)>=0)
    if p.airframe==16 and p.position.y-h<=p.WATER_LEVEL+.03 and p.gear<.1:approach=true
    var slow:bool=p.speed<rotate*(1.30 if _near else 1.18) or p.stalled
    _safe_landing=approach and vy<=.7 and vy>=-6. and absf(p.roll)<.31 and p.speed>=rotate*.84 and p.speed<rotate*1.83 and not p.stalled
    _air_time+=elapsed
    var lifting:bool=_air_time<5. and vy>=-.55 and p.speed>=rotate*.83 and not p.stalled
    if vertical:
        _safe_landing=vy>=-3.6 and p.instrument_speed()<16. and p.basis.y.y>.79
        lifting=false
    # Use AGL, not altitude above sea level. Do not penalise a helicopter's hover.
    var ceiling:=clampf(rotate*1.75,50.,120.)+(18. if _near else 0.)
    _slow_low=not vertical and h<ceiling and slow and vy<(3. if _near else 1.5)
    var sink:=maxf(0.,-vy)
    var urgent:bool=sink>3.6 and h<clampf(10.+sink*3.1,28.,340.)
    var ahead:bool=g.hud._terrain_ahead and g.hud.is_visible_in_tree() and (not vertical or p.instrument_speed()>8.)
    _near=not _safe_landing and not lifting and (_slow_low or urgent or ahead)
    if _near:_offer(Alert.HEIGHT,"PullUp",98 if urgent else 92,12.)

static func direction(p,source:Vector3)->String:
    var d:Vector3=source-p.position
    if absf(d.y)<maxf(6.,d.length()*.023):return "MissileMissile"
    # Relative to the airframe, never the free-look camera. Altitude is world Y.
    var local:Vector3=p.basis.transposed()*d
    var index:=(1 if local.x>0. else 3) if absf(local.x)>absf(local.z) else (0 if local.z<0. else 2)
    return LOW_HIGH[index][int(d.y>0.)]

func _traffic(g,live):
    var failed:bool=live!=null and live.health._jammed
    _incoming=g.warning>0. and (live==null or live._warned)
    if _incoming and not failed:
        var line:="MissileMissile"
        if g.sparks and is_instance_valid(g.sparks.opponent):
            var point:Vector3=g.sparks.opponent.position
            if g.sparks.incoming>0. and g.sparks.response.visible:point=g.sparks.response.position
            line=direction(g.player,point)
        _offer(Alert.INBOUND,line,96)
    var ring=g.focus_ring
    var lock:int=ring.index if ring and ring.ready and is_instance_valid(ring.current) else -1
    if lock!=_locked:
        _locked=lock
        _spoken&=~(1<<Alert.LOCK)
    if lock<0 or g.warning>0. or g.tag_target>=0 or g.tag_cd>0. or g.free_flight:return
    if g.player.is_rotor():
        if not g.comet_view or g.comet_view.remaining<=0:return
    elif not g.craft.wing or g.craft.wing.count<=0:return
    var radio:bool=live!=null and live.radar_round()
    if radio and failed:return
    _offer(Alert.LOCK,"ShootShoot" if radio else "LaunchAuthorised",35)

func _envelope(g,elapsed:float,vertical:bool):
    var p=g.player
    var top:float=lerpf(p._profile.surface_kmh,p._profile.top_kmh,0. if p._fixed_gear else smoothstep(2000.,9500.,p.position.y))
    var v:float=p.instrument_speed()
    var limit:float=Fleet.TOP_KMH[g.vehicle_id()] if p.is_rotor() else maxf(p._profile.rotate*4.4,top-p.store_loss)
    var ratio:float=3.6*v/limit
    if ratio>=.975:
        _offer(Alert.FAST,"MaximumSpeed",62,22.)
        if g.throttle>.86 and ratio>=1.:_offer(Alert.REDUCE,"ThrottleBackEngine",58,22.)
    if vertical or _safe_landing or _near or _air_time<2.:
        _high_alpha=0.
        _high_g=0.
        return
    var low:bool=v<.86*p.takeoff_speed
    if low:
        _offer(Alert.SLOW,"MinimumSpeed",61,16.)
        if g.throttle<.55 and p.fuel_power and p.engine_ceiling>.8:_offer(Alert.POWER,"Power",60,16.)
    var normal:float=p._profile.load_limit
    var overload:bool=_specific_g>=normal*.94 or _specific_g< -minf(3.2,normal*.62)
    var flow:Vector3=p.basis.transposed()*(p.velocity-p.wind)
    var alpha:=absf(rad_to_deg(atan2(-flow.y,-flow.z))) if flow.length_squared()>100. else 0.
    _high_alpha=_high_alpha+elapsed if alpha>=19. else 0.
    _high_g=_high_g+elapsed if overload else 0.
    if _high_alpha>.25 and _high_g>.25:
        _offer(Alert.COMBINED,"MaximumG",74,13.)
    elif _high_alpha>.30:
        _offer(Alert.ANGLE,"MaximumAngleOfAttack" if alpha>=28. else "AngleOfAttackOverLimit",71,13.)
    elif _high_g>.25:_offer(Alert.LOAD,"GOverLimit",72,13.)

func _fuel(g):
    var amount:=_weight(g)
    var fraction:float=amount/TANK_KG[g.vehicle_id()]
    var route:float=Vector2(g.player.position.x,g.player.position.z).length()
    if g.dynamics._forecast>0. and not g.escort and fraction<.5:
        var reach:float=g.dynamics._forecast*fraction*maxf(g.player.speed,g.player.takeoff_speed)*.86
        if route>3500. and reach<=route:_return=true
        elif reach>route*1.2 or route<2000.:_return=false
    else:_return=false
    if _return or (fraction<=.20 and fraction>.08):_offer(Alert.RETURN,"BingoFuel" if _return else "Bingo",51)
    for i in CROSSED.size():
        if _kg>CROSSED[i] and amount<=CROSSED[i]:
            _fuel_index=i
            _fuel_until=_now+7.
            _spoken&=~(1<<Alert.QUANTITY)
            _next[Alert.QUANTITY]=0.
    _kg=amount
    if fraction<=0.:
        _offer(Alert.EMPTY,"MasterWarning",84)
        _fuel_index=-1
    elif _fuel_index>=0 and _now<_fuel_until and amount<=CROSSED[_fuel_index]:
        _offer(Alert.QUANTITY,FUEL_LINES[_fuel_index],54+_fuel_index)

func _systems(g,live):
    var hold:=_holding(g)
    if _auto and not hold and not g.player.fuel_power:_auto_fail=true
    _auto=hold
    if hold or g.player.fuel_power:_auto_fail=false
    if _auto_fail:_offer(Alert.AUTO,"ACSFailure",87)
    if g.cabin.offline==1:_offer(Alert.PANEL,"AttitudeIndicationFailure",64)
    elif g.cabin.offline!=0:_offer(Alert.PANEL,"WarningWarning",64)
    if not live:return
    var health=live.health
    if health.burning:
        if _fire_side<0:
            var engines=g.condition.integrity
            _fire_side=4 if engines[4]<=engines[5] else 5
            if engines[4]==engines[5] and g.condition.changed in [2,5]:_fire_side=5
        if Fleet.jet(g.vehicle_id()) or g.vehicle_id() in [3,4,15,16]:
            _offer(Alert.FIRE,"LeftEngineFire" if _fire_side==4 else "RightEngineFire",94,10.)
            if g.throttle>.56:_offer(Alert.THRUST,"ThrottleBackLeftEngine" if _fire_side==4 else "ThrottleBackRightEngine",82,12.)
        else:
            _offer(Alert.FIRE,"MasterWarning",94,10.)
            if g.throttle>.56:_offer(Alert.THRUST,"ThrottleBackEngine",82,12.)
    else:_fire_side=-1
    if health.parts[1]<35.:_offer(Alert.HYDRAULICS,"HydrolicsFailure",69)
    elif health.gear_fault or health.flap_fault or health.parts[1]<70.:
        _offer(Alert.CONTROL,"FlightControls",56)
    if health.parts[4]<45. and not health._jammed:_offer(Alert.SYSTEM,"SystemsFailure",59)
    if not health._jammed:
        _optical=live.eyes.glasses>0
        return
    if g.traffic:
        # No "ECM failure" for an empty dispenser: the electrical scan and
        # the radio unit must both be out before reporting the combined fault.
        if health.parts[2]<=0.:_offer(Alert.ELECTRIC,"ECMFailure",73)
        if _optical:_offer(Alert.OPTICS,"EOSFailure",76)
        if live.cfg.visor>0 and live.radar_round():_offer(Alert.HELMET,"NCSFailure",75)
        if g.warning>0. or live.rwr>0. or live._illumination:
            _offer(Alert.RECEIVER,"MLWSFailure" if live.threat_type==0 else "TWSFailure",80)
        _offer(Alert.RADAR,"RadarFailure",70)
    else:_offer(Alert.OPTICS,"EOSFailure",70)

func tick(g,dt:float):
    var p=g.player
    if g.paused or g.live_preview or g.phase!="flight" or not p.airborne or p.crashed or not g.rita_on or g.mix_values[PILOT]<=.0001 or g.volume<=.0001:
        if _live:silence(g)
        return
    if not _live:
        _live=true
        _auto=_holding(g)
        _kg=_weight(g)
    _now+=dt
    _sample+=dt
    if _sample>=PERIOD or (_sample>0. and g.warning>0. and not _incoming):
        var elapsed:=_sample
        _sample=0.
        _present=0
        _priority=0
        _best=-1
        var live=g.sortie.live
        var vertical:bool=p.is_rotor() or p.airframe==14 and live!=null and live.rig._hovering
        _height(g,elapsed,vertical)
        _traffic(g,live)
        _envelope(g,elapsed,vertical)
        _fuel(g)
        _systems(g,live)
        _choose()
    if busy():g.sound._master_duck=minf(g.sound._master_duck,.58)
