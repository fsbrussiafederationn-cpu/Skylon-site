extends Node3D
## Fixed-step game flight controller. Local +X is right, -Z is forward.
## The wheel contact point is the origin. All coefficients are game tuning.
const Fleet=preload("res://fleet/catalog.gd")
const Rotor=preload("res://fleet/controls/rotor.gd")
# Keep the original three mission slots stable across saved careers.
var airframe:=-1
var rotor:=Rotor.new()
const GRAVITY := 9.81
const RUNWAY_START := Vector3(0, .12, 1380)
# Game targets in km/h at 70% and 100% throttle in level flight.
# Jets pick up their upper speed range progressively above the valleys.
const CRUISE_THROTTLE := .70
const PROFILES := [
    {"rotate":67., "power":14.0, "surface_kmh":1310., "cruise_kmh":917., "top_kmh":2655., "spool":1.85,
        "roll_rate":113., "pitch_rate":24., "yaw_rate":9., "load_limit":6.2,
        "damping":4.3, "turn_drag":.41, "bank":73., "pivot":75., "swing":54.},
    {"rotate":60., "power":16.4, "surface_kmh":1250., "cruise_kmh":1800., "top_kmh":2600., "spool":2.65,
        "roll_rate":157., "pitch_rate":30., "yaw_rate":13., "load_limit":7.5,
        "damping":6.3, "turn_drag":.36, "bank":78., "pivot":127., "swing":87.},
    {"rotate":31., "power":6.2, "surface_kmh":236., "cruise_kmh":185., "top_kmh":236., "spool":3.55,
        "roll_rate":96., "pitch_rate":27., "yaw_rate":13., "load_limit":4.3,
        "damping":5.2, "turn_drag":.66, "bank":65., "pivot":45., "swing":28.}
]

@export var stability_assist := true
var speed := 0.
var airborne := false
var crashed := false
var stalled := false
var velocity := Vector3.ZERO
# For instruments only. Body rotation never depends on Euler angle limits.
var roll := 0.
var pitch := 0.
var heading := 0.
var engine := 0.
var takeoff_speed := 67.
var store_loss:=0.
var gear := 1.0   # animation progress, 1 down
var flap := 0.0   # animation progress, 1 extended
var acro := false
var _profile: Dictionary = PROFILES[0]
var _path := Basis.IDENTITY # wheels on the ground only
var _roll_rate := 0.0
var _pitch_rate := 0.0
var _yaw_rate := 0.0
var _incidence := 0.0
var _last_ground := .12
var _low_speed_time := 0.0
var _fixed_gear := false

# Optional free-flight air mass. Standalone physics, records and the legacy
# presets keep the same initial conditions with all multipliers at one.
# Velocity is ground-relative; once airborne 'speed' is air-relative.
var strips: Array[Vector2] = []
var environment_gain := 0.
var mass_ratio := 1.
var atmosphere := 1.
var wind := Vector3.ZERO
var disturbance := Vector3.ZERO
var grip := 1.
var mach_drag := 0.
var fuel_power := true
var _brake_pressure := 0.
var _tyre_slip := 0.

# Optional second-generation response. The basic model stays deterministic
# for legacy courses. All rates are game values, integrated on physics ticks.
var assist_blend:=1.
var wing_bias:=0.
var asymmetry:=0.
var panel_lift:=1.
var roll_authority:=1.
var yaw_authority:=1.
var pitch_authority:=1.
var engine_ceiling:=1.
var differential_brakes:=false
# Contact is separate from runway eligibility (missions and fuel).
var grass_landing:=true
var sample_ground:=Callable()
var sweep_bonus:=0.
var gear_failure:=false
var skidding:=false
var deck_mode:=false
var afloat:=false
var water_stay:=0.
var turn_cost:=1.
var bolt_drag:=0.
var armor_mass:=0.
const Deck=preload("res://sortie/carrier.gd")
var brushed:=false
var _skim_used:=false
var _surface_up:=Vector3.UP
var _probe_in:=0.
const WATER_LEVEL:=-12.
const MAX_GRADE:=.255
var brake_balance:=0.
var wake:=Vector3.ZERO
var spool_kick:=0.
var _recovery_lag:=0.
var _fall_time:=0.
var _asymmetry:=0.
var _rock_speed:=0.
var _rock:=0.
var left_lift:=1.
var right_lift:=1.
var _reversed:=0.


func strip_index(at:Vector3) -> int:
    if deck_mode and Deck.on_deck(at):return 0
    if absf(at.x)<=32.5 and absf(at.z)<=1530.: return 0
    for i in strips.size():
        if absf(at.x-strips[i].x)<=32.5 and absf(at.z-strips[i].y)<=1530.:return i+1
    return -1

func near_runway(at:Vector3) -> bool:
    if absf(at.x)<270. and absf(at.z)<3500.: return true
    for center in strips:
        if absf(at.x-center.x)<270. and absf(at.z-center.y)<3500.:return true
    return false

func is_rotor()->bool:
    return Fleet.rotor(airframe)

# The variometer displays climb separately on helicopters. Keep HUD,
# replay and cockpit in agreement. Physics and saved samples stay in SI.
func instrument_speed()->float:
    return Vector2(velocity.x,velocity.z).length() if is_rotor() else speed

func rotor_action(key:String,g)->bool:
    return is_rotor() and rotor.action(key,g)

const PROP_ROTATE:=[32.,29.,35.,27.,23.,38.]

static func base_rotation(id:int)->float:
    if Fleet.rotor(id):return 15.
    if id>=11:return float(Fleet.NEW_PROFILES[id-11].rotate)
    if id>=5:return float(PROP_ROTATE[id-5])
    return float(PROFILES[clampi(id,0,2)].rotate)

func _prop_profile()->Dictionary:
    var i:=airframe-5
    var profile:Dictionary=PROFILES[2].duplicate()
    profile.top_kmh=float(Fleet.TOP_KMH[airframe])
    profile.surface_kmh=profile.top_kmh
    profile.cruise_kmh=float(Fleet.CRUISE_KMH[airframe])
    # Heavy utility, agricultural, aerobatic, bush, vintage and sport.
    profile.rotate=PROP_ROTATE[i]
    profile.power=[6.5,7.2,10.4,7.0,5.3,11.3][i]
    profile.roll_rate=[66.,103.,171.,84.,81.,125.][i]
    profile.pitch_rate=[21.,28.,41.,26.,24.,32.][i]
    profile.yaw_rate=[10.,14.,19.,14.,12.,16.][i]
    profile.load_limit=[3.7,4.4,6.6,4.2,3.8,5.2][i]
    profile.damping=[4.,5.3,7.7,4.8,4.1,6.1][i]
    return profile

func reset_runway(kind: int) -> void:
    _profile = PROFILES[clampi(kind, 0, PROFILES.size()-1)]
    if airframe>=11 and airframe<Fleet.COUNT:
        _profile=Fleet.NEW_PROFILES[airframe-11].duplicate()
        _profile.top_kmh=Fleet.TOP_KMH[airframe]
        _profile.cruise_kmh=Fleet.CRUISE_KMH[airframe]
    elif kind==2 and airframe>=5 and Fleet.prop(airframe):_profile=_prop_profile()
    rotor.reset(false)
    takeoff_speed = 15. if is_rotor() else _profile.rotate
    transform = Transform3D(Basis.IDENTITY, RUNWAY_START)
    _path = Basis.IDENTITY
    speed = 0.
    velocity = Vector3.ZERO
    airborne = false
    stalled = false
    crashed = false
    engine = 0.
    pitch = 0.
    roll = 0.
    heading = 0.
    gear = 1.
    flap = 0.
    acro = false
    afloat=false
    skidding=false
    gear_failure=false
    water_stay=0.
    _fixed_gear = (kind==2 and airframe not in [15,16]) or is_rotor()
    brushed=false
    _skim_used=false
    _surface_up=Vector3.UP
    _probe_in=0.
    _roll_rate = 0.
    _pitch_rate = 0.
    _yaw_rate = 0.
    _incidence = 0.
    _brake_pressure = 0.
    _tyre_slip = 0.
    _recovery_lag=0.
    _fall_time=0.
    _asymmetry=0.
    _rock=0.
    _rock_speed=0.
    _reversed=0.
    brake_balance=0.
    spool_kick=0.
    left_lift=1.
    right_lift=1.
    _last_ground = RUNWAY_START.y
    _low_speed_time = 0.

# Races and escort formations share the air-start speed, so they cannot
# outrun the biplane before its pilot has even touched the controls.
static func start_speed(kind: int) -> float:
    var profile: Dictionary = PROFILES[clampi(kind, 0, PROFILES.size()-1)]
    return minf(profile.rotate*2.7,profile.cruise_kmh/3.6)

func air_start(kind: int, at: Vector3, bearing: float) -> void:
    reset_runway(kind)
    position = at
    gear = 1. if _fixed_gear else 0.
    airborne = true
    speed = start_speed(kind)
    if airframe>=3 and airframe<Fleet.COUNT:
        speed=Fleet.CRUISE_KMH[airframe]/3.6
    if is_rotor():rotor.reset(true)
    velocity = Vector3.FORWARD*speed
    engine = CRUISE_THROTTLE
    turn_course(bearing)

func turn_course(angle: float) -> void:
    var turn := Basis(Vector3.DOWN,angle)
    basis = (turn*basis).orthonormalized()
    _path = (turn*_path).orthonormalized()
    velocity = turn*velocity
    heading = fposmod(heading+angle,TAU)

func tick(delta: float, stick: Vector2, rudder: float, throttle: float, brake: bool, ground: float) -> void:
    if crashed or delta <= 0.: return
    if airborne:afloat=false
    stick = stick.clamp(Vector2(-1,-1),Vector2.ONE)
    rudder = clampf(rudder,-1.,1.)
    var demand := clampf(throttle,0.,engine_ceiling) if fuel_power else 0.
    if is_rotor():
        rotor.tick(self,delta,stick,rudder,demand,brake,ground)
        return
    var response: float = _profile.spool
    if environment_gain>0.:
        response *= lerpf(1.,.80 if demand>engine else 1.28,environment_gain)
        response *= lerpf(1.,.78,smoothstep(2500.,10500.,position.y)*environment_gain)
    var prev_engine:=engine
    engine = lerpf(engine,demand,1.-exp(-delta*response))
    spool_kick=lerpf(spool_kick,clampf((engine-prev_engine)/maxf(delta,.0001),-2.,2.),1.-exp(-delta*7.))
    gear = 1. if _fixed_gear else clampf(gear,0.,1.)
    flap = clampf(flap,0.,1.)
    takeoff_speed = _profile.rotate*(1.-.09*flap)
    if environment_gain>0.:
        takeoff_speed *= sqrt(mass_ratio/atmosphere)
        if not airborne: takeoff_speed += clampf(-_path.z.dot(wind),-takeoff_speed*.21,takeoff_speed*.21)
    var was_airborne:=airborne
    var prior_motion:=velocity
    brushed=false
    if airborne:
        _fly(delta,stick,rudder,brake,ground)
    else:
        _rollout(delta,stick,rudder,brake,ground)
    _last_ground = ground
    if not crashed:
        var old_y:=position.y
        position+=velocity*delta
        # Resolve against the terrain at the new X/Z, including rising slopes.
        # Avoid any additional map reads at cruising height.
        if was_airborne:
            if old_y-ground>3.:_skim_used=false
            if minf(old_y,position.y)<=ground+1.5+velocity.length()*delta:
                var surface:=_height_at(position,ground)
                if position.y<=surface and (old_y-ground>position.y-surface or position.y<surface-.1):
                    # Interpolate velocity at the instant of contact. The last
                    # partial frame of lift must not erase a hard impact.
                    var gap:=maxf(0.,old_y-ground)
                    var hit:=gap/maxf(.0001,gap+surface-position.y)
                    _touchdown(surface,prior_motion.lerp(velocity,clampf(hit,0.,1.)))
        elif not airborne:
            var surface:=_height_at(position,ground)
            if _obstructed(surface-ground,surface,delta):
                crashed=true
            else:
                position.y=surface
    if crashed:
        speed = 0.
        velocity = Vector3.ZERO
        return
    pitch = asin(clampf(-basis.z.y,-1.,1.))
    # No well-defined magnetic course exactly at the zenith or nadir.
    if absf(basis.z.y)<.99999:
        roll = atan2(-basis.x.y,basis.y.y)
        heading = fposmod(atan2(-basis.z.x,basis.z.z),TAU)

func _rollout(dt: float, stick: Vector2, rudder: float, brake: bool, ground: float) -> void:
    var accel := float(_profile.power)*engine - .65 - (.00024+.00019*flap)*speed*speed
    if environment_gain>0.:
        _brake_pressure = move_toward(_brake_pressure,1. if brake else 0.,dt*(4.8 if brake else 7.))
        # Wind affects rotation speed and rolling drag, not gravity.
        var axwind:=_path.z.dot(wind)
        accel -= (.00024+.00019*flap)*((speed+axwind)*absf(speed+axwind)-speed*speed)
        accel += _profile.power*engine*(sqrt(atmosphere)-1.)
        accel = accel/mass_ratio - 25.*grip*_brake_pressure
    else:
        accel/=mass_ratio
        if brake:accel-=25.
    if strip_index(position)<0:
        if afloat:accel-=.34+speed*.018
        else:accel-=1.1+speed*.029
        _probe_in-=dt
        if _probe_in<=0.:
            _probe_in=.06
            _surface_up=_support(ground)
    else:
        _surface_up=Vector3.UP
        _probe_in=0.
    if _obstructed(ground-_last_ground,ground,dt) or _surface_up==Vector3.ZERO:
        crashed = true
        return
    var bias:=rudder if differential_brakes and brake else 0.
    brake_balance=move_toward(brake_balance,bias,dt*4.)
    accel+=absf(brake_balance)*7.*grip if brake else 0.
    # The skid drag has to be integrated BEFORE the speed update. Once
    # stopped, let the ground crew extend intact gear for a new departure.
    if skidding:
        accel=minf(accel,-7.2-speed*.061)
        _incidence=0.
        if gear>=.98 and not gear_failure:skidding=false
    speed = clampf(speed+accel*dt,0.,minf(takeoff_speed*2.15, _profile.top_kmh/3.6))
    var steer := 0. if skidding else clampf(rudder+.6*stick.x,-1.,1.)
    var wheel_rate := 0.49*smoothstep(0.,8.,speed)/(1.+speed*.062)
    if environment_gain>0.:
        var rolling:=smoothstep(0.,maxf(10.,takeoff_speed*.42),speed)
        var side:=wind.dot(_path.x)
        # A soft tyre response makes the touchdown crab angle settle over
        # several wheel revolutions rather than snapping to runway heading.
        var slip:=side*.034*rolling/grip
        _tyre_slip=lerpf(_tyre_slip,slip,1.-exp(-dt*grip*3.))
        steer -= side*.008*rolling
        wheel_rate *= lerpf(1.,grip,rolling)
    var braking_turn:=.44*brake_balance*smoothstep(0.,2.5,speed)*grip
    _yaw_rate = lerpf(_yaw_rate,steer*wheel_rate+braking_turn,1.-exp(-6.*dt))
    _path = _path.rotated(Vector3.DOWN,_yaw_rate*dt).orthonormalized()
    var weight := smoothstep(takeoff_speed*.68,takeoff_speed,speed)
    _incidence = 0. if skidding else lerpf(_incidence,deg_to_rad(11.)*weight*smoothstep(.055,.37,stick.y),1.-exp(-4.3*dt))
    position.y = ground
    var rolling:=_path
    if _surface_up!=Vector3.UP:
        var forward:=(-_path.z).slide(_surface_up).normalized()
        rolling=Basis.looking_at(forward,_surface_up)
    basis = (rolling*Basis(Vector3.RIGHT,_incidence)).orthonormalized()
    velocity = -_path.z*speed + _path.x*clampf(_tyre_slip,-speed*.2,speed*.2)
    if not skidding and speed >= takeoff_speed and _incidence > deg_to_rad(3.) and not brake:
        velocity = (-rolling.z*speed+rolling.x*_tyre_slip).rotated(rolling.x,minf(_incidence,deg_to_rad(6.)))
        airborne = true

func _fly(dt: float, stick: Vector2, rudder: float, brake: bool, ground: float) -> void:
    var height := position.y-ground
    if velocity.is_zero_approx() and speed>0.: velocity=-basis.z*speed
    var relative:=velocity-wind
    if environment_gain>0.:speed=relative.length()
    var density := exp(-maxf(0.,position.y)/18500.)*atmosphere
    var upper := 0. if _fixed_gear else smoothstep(2000.,9500.,position.y)
    var top:=maxf(_profile.rotate*1.22,(lerpf(_profile.surface_kmh,_profile.top_kmh,upper)-store_loss)/3.6)
    var pressure: float = speed*speed*density/(_profile.rotate*_profile.rotate)
    pressure /= mass_ratio
    var response := smoothstep(.08,1.08,pressure)
    var flow := relative.normalized()
    var facing := clampf(-basis.z.dot(flow),-1.,1.)
    var attached := smoothstep(.53,.96,facing)
    var detached := 1.-attached
    var lift_max := minf(_profile.load_limit,pressure*(1.85+.36*flap))*GRAVITY
    var over := pressure*(1.+flap*.2)<.56 or facing<.77
    _low_speed_time = clampf(_low_speed_time+(dt if over else -dt*2.),0.,.65)
    if _low_speed_time>.43: stalled=true
    if pressure>.84 and facing>.91 and _low_speed_time<.16: stalled=false
    var lift_fraction := (1.-.78*detached)*(1.-.67*smoothstep(.33,.6,_low_speed_time))
    var lateral_drop:=0.
    if environment_gain>0.:
        # A long flow separation takes longer to recover than a brief buffet.
        _fall_time=clampf(_fall_time+(dt if over else -dt*.65),0.,6.)
        var restore_time:=.19+.23*_fall_time
        _recovery_lag=lerpf(_recovery_lag,float(stalled or over),1.-exp(-dt/(.24 if over else restore_time)))
        var detached_weight:=environment_gain*_recovery_lag
        var sideflow:=clampf(flow.dot(basis.x),-1.,1.)
        var yaw_motion:=clampf(_yaw_rate,-.9,.9)
        var split:=clampf(.61*sideflow+.53*yaw_motion+.18*_roll_rate,-.9,.9)
        _asymmetry=lerpf(_asymmetry,split*detached_weight,1.-exp(-dt*3.2))
        left_lift=lift_fraction*(1.-maxf(0.,-_asymmetry))
        right_lift=lift_fraction*(1.-maxf(0.,_asymmetry))
        lift_fraction=.5*(left_lift+right_lift)
        lateral_drop=(left_lift-right_lift)*.87
        # Weakly damped rock in a flat stalled descent. Natural bank, pedal
        # and sideslip excite it. Time integration keeps the motion continuous.
        var leaf:=detached_weight*smoothstep(2.,11.,-velocity.y)*smoothstep(.2,.82,basis.y.y)
        var coupling:=clampf(.5*_roll_rate+sideflow,-1.,1.)*leaf
        _rock_speed+=dt*(-4.5*_rock-(2.3-1.6*leaf)*_rock_speed+3.1*coupling)
        _rock=clampf(_rock+dt*_rock_speed,-.7,.7)
        lateral_drop+=leaf*clampf(_rock_speed*.24-_rock*.39,-.45,.45)
        response*=1.-detached_weight*.34
        var tail:=smoothstep(.08,.84,-facing)*smoothstep(2.,16.,speed)
        var broadside:=clampf(wind.dot(basis.x)*.038+.38*sideflow,-.65,.65)
        _reversed=lerpf(_reversed,broadside*tail*environment_gain,1.-exp(-dt*3.4))
    var capacity := lift_fraction*lift_max*panel_lift
    var assist := stability_assist and not acro
    # Assist follows a bank target for small inputs. Full stick always rolls
    # through inverted. Neutral levels towards whichever horizon is nearer.
    var lateral := stick.x
    var horiz := sqrt(maxf(0.,1.-basis.z.y*basis.z.y))
    var leveling := smoothstep(.1,.45,horiz)*attached*assist_blend if assist else 0.
    if leveling>0.:
        var bank := atan2(-basis.x.y,basis.y.y)
        var nearest := wrapf(bank,-PI*.5,PI*.5)
        var target := stick.x*deg_to_rad(_profile.bank)
        var limited := clampf((target-nearest)*1.8,-1.,1.)
        lateral = lerpf(lateral,limited,leveling*(1.-smoothstep(.72,.93,absf(stick.x))))
    # Body rates are independent of velocity. Acro gives extra rotational
    # authority at low energy, but never rotates the velocity vector for free.
    var pivot := (1.-smoothstep(.82,2.4,speed/_profile.rotate)) if acro else 0.
    var authority := (.32+.68*smoothstep(.0,.75,engine))*pivot
    var roll_eff := maxf(.18+.82*response,authority)
    var normal_pitch := minf(deg_to_rad(_profile.pitch_rate),_profile.load_limit*GRAVITY/maxf(1.,speed))
    var pitch_eff := lerpf(normal_pitch*(.25+.75*response),deg_to_rad(_profile.pivot),authority)
    var yaw_eff := lerpf(deg_to_rad(_profile.yaw_rate)*(.25+.75*response),deg_to_rad(_profile.swing),authority)
    var elevator := stick.y*pitch_eff
    if stalled and not acro: elevator-=smoothstep(.0,.45,1.-pressure)*.31*basis.y.y*maxf(0.,1.-absf(stick.y))
    if assist: elevator*=lerpf(1.-.5*assist_blend,1.,smoothstep(3.,72.,height))
    var damp := 1.-exp(-dt*_profile.damping/mass_ratio)
    if environment_gain>0.:
        # Light adverse yaw in unassisted rolls and extra damping under load.
        if not assist: rudder-=.075*environment_gain*_roll_rate*attached
        var overspeed:=smoothstep(.72,1.12,speed/top)
        roll_eff *= (1.-.24*overspeed*environment_gain)/sqrt(mass_ratio)
        var heavy:=smoothstep(.5,1.2,pressure)*smoothstep(.2,.52,absf(_pitch_rate))
        elevator*=1.-.10*heavy*environment_gain
        if _fixed_gear and not assist: lateral-=.035*engine*environment_gain
        if not acro:
            var recentre:=1.-smoothstep(.06,.68,stick.length())
            elevator-=relative.dot(basis.y)*.0015*recentre*environment_gain*detached
    if _fixed_gear: lateral-=spool_kick*.078*environment_gain*(.55 if assist else 1.)
    lateral=lateral*roll_authority+wing_bias
    rudder=rudder*yaw_authority+engine*asymmetry
    elevator*=pitch_authority
    _roll_rate = lerpf(_roll_rate,lateral*deg_to_rad(_profile.roll_rate)*roll_eff,damp)
    _pitch_rate = lerpf(_pitch_rate,elevator,damp)
    _yaw_rate = lerpf(_yaw_rate,rudder*yaw_eff,damp*.8)
    # Gravity compensation and coordinated turns fade out in separated flow.
    var vertical := basis.y.y*GRAVITY
    var support := smoothstep(.12,.95,pressure)*attached
    var bank_factor := basis.y.y/maxf(horiz,.01)
    var trim := vertical*lerpf(1.,1./maxf(.27,bank_factor*bank_factor),leveling*(1.-absf(stick.x)*absf(stick.x)*absf(stick.x)))
    var coordinated := support/maxf(16.,speed)
    var pitch_turn := (trim-vertical)*coordinated
    var yaw_turn := -GRAVITY*basis.x.y*coordinated
    # Retain clean rolls at the biplane’s lower cruise speed.
    if _fixed_gear: yaw_turn *= 1.-.4*smoothstep(.72,.93,absf(stick.x))
    # Weathercock into the airflow on release. At reversed flow, a gentle
    # nose-down moment breaks a perfectly symmetrical tailslide.
    var align := (.24+1.32*detached)*smoothstep(2.,21.,speed)
    var recovery := 1.-.96*authority
    var tip := smoothstep(.06,.8,-facing)*smoothstep(5.,29.,speed)
    var pitch_restore := (basis.y.dot(flow)*align-tip)*recovery*(1.-absf(stick.y))
    var yaw_restore := basis.x.dot(flow)*align*recovery*(1.-absf(rudder))
    var rates := Vector3(_pitch_rate+pitch_turn+pitch_restore,-_yaw_rate-yaw_turn-yaw_restore,-_roll_rate)
    rates+=disturbance+wake
    rates.z-=lateral_drop
    rates.y+=_reversed
    if rates.length_squared()>1e-10:
        basis = (basis*Basis(rates.normalized(),rates.length()*dt)).orthonormalized()
    # Resolve aerodynamic forces normal to air travel, thrust along the nose,
    # and drag opposite the actual motion (including a backwards slide).
    var up := basis.y
    var right := basis.x
    var wing_normal := up-flow*flow.dot(up)
    var fin_normal := right-flow*flow.dot(right)
    var lift := clampf(trim+.49*_pitch_rate*speed-3.85*relative.dot(up),-capacity*.8,capacity)
    var skid := clampf(.42*_yaw_rate*speed-3.8*relative.dot(right),-capacity*.68,capacity*.68)
    lift*=panel_lift
    var load := lift/GRAVITY
    # Match thrust to drag at two points. Extra drag from turns, flaps,
    # extended gear and weather still costs real speed between them.
    var ratio := speed/top
    var cruise := minf(_profile.cruise_kmh/3.6/top,.82)
    var power:float = _profile.power*sqrt(density)
    power *= lerpf(1.,sqrt(density),environment_gain*(.82 if _fixed_gear else .26))
    # Let players reach top speed in one pass across the 60 km map.
    power += _profile.power*upper*(.85+minf(ratio,1.)*1.5)
    var turn:float = _profile.turn_drag/(1.+sqrt(pressure)*.16)
    var level_drag := .19+turn+(.16*pressure if _fixed_gear else 0.)
    var cruise_power := lerpf(level_drag,power,cruise*cruise)
    var thrust: float
    if engine>=CRUISE_THROTTLE:
        thrust = lerpf(cruise_power,power,(engine-CRUISE_THROTTLE)/(1.-CRUISE_THROTTLE))
    else:
        # Keep a useful climb margin at half power on the slower biplane.
        var pull := engine/CRUISE_THROTTLE
        if _fixed_gear: pull+=.7*pull*(1.-pull)
        thrust = cruise_power*pull
    var drag := maxf(0.,power-level_drag)*ratio*ratio
    drag += turn*(load*load+.2*absf(skid))
    drag += turn*(turn_cost-1.)*maxf(0.,load*load-1.)
    drag += .19+pressure*((.16 if _fixed_gear else .46)*gear+.92*flap)
    drag += speed*(.42*detached+.08*(1.-facing*facing)) + (.13*speed if brake else .0)
    if environment_gain>0.:
        # Cushion at flare height. Its drag relief is removed in separated
        # flow, inverted attitudes and steep dives.
        var cushion:float=(1.-smoothstep(1.,_profile.rotate*.23,height))*attached*maxf(0.,up.y)*environment_gain
        var transonic:=mach_drag if not _fixed_gear else 0.
        lift+=clampf(-velocity.y,0.,5.)*.26*cushion
        thrust/=mass_ratio
        drag=(drag*(1.-cushion*.11)+transonic+.016*absf(relative.dot(right))*environment_gain)/mass_ratio
        if not fuel_power: drag+=.36*response
    elif mass_ratio!=1.:thrust/=mass_ratio
    if airframe==13:drag*=1.08-.08*sweep_bonus
    drag+=bolt_drag*smoothstep(0.,130.,speed)
    var force := Vector3.DOWN*GRAVITY+wing_normal*lift+fin_normal*skid-basis.z*thrust-flow*drag
    # A stalled wing still presents a broad face to a descending air mass.
    # Banking unloads one side, sending the descent sideways.
    force -= wing_normal * (.44*detached*relative.dot(up))
    # Cap the air-relative velocity, preserving wind drift in world space.
    relative = (relative+force*dt).limit_length(maxf(_profile.rotate*1.22,(_profile.top_kmh-store_loss)/3.6))
    velocity = relative+wind
    speed = relative.length()

func _height_at(at:Vector3,fallback:float)->float:
    return float(sample_ground.call(at)) if sample_ground.is_valid() else fallback

func _obstructed(step:float,height:float,dt:float)->bool:
    # A gentle ramp is continuous even with a long step. Small seams
    # (including the lip of the apron) should never look like a rock face.
    if afloat and height<=WATER_LEVEL+.01:return false
    return height<=WATER_LEVEL+.01 or absf(step)>.48+speed*dt*MAX_GRADE

func _support(height:float)->Vector3:
    if height<=WATER_LEVEL+.01:return Vector3.UP if airframe==16 and gear<.1 else Vector3.ZERO
    if strip_index(position)>=0 or not sample_ground.is_valid():return Vector3.UP
    # Probe the footprint for shoreline, excessive slope and sharp ridges.
    const R:=3.
    var x0:=_height_at(position-Vector3.RIGHT*R,height)
    var x1:=_height_at(position+Vector3.RIGHT*R,height)
    var z0:=_height_at(position-Vector3.BACK*R,height)
    var z1:=_height_at(position+Vector3.BACK*R,height)
    if minf(minf(x0,x1),minf(z0,z1))<=WATER_LEVEL+.01:return Vector3.ZERO
    if maxf(absf(x1+x0-2.*height),absf(z1+z0-2.*height))>1.10:return Vector3.ZERO
    var grade:=Vector2(x1-x0,z1-z0)/(2.*R)
    if grade.length_squared()>MAX_GRADE*MAX_GRADE:return Vector3.ZERO
    return Vector3(-grade.x,1.,-grade.y).normalized()

func _touchdown(ground:float,motion:=Vector3.INF)->void:
    afloat=airframe==16 and ground<=WATER_LEVEL+.01 and gear<.1
    var on_strip:=strip_index(position)>=0 or afloat
    var up:=_support(ground)
    if up==Vector3.ZERO or (not grass_landing and not on_strip) or ground-position.y>1.5:
        crashed=true
        return
    var sink:float=-motion.dot(up) if motion.is_finite() else -velocity.dot(up)
    var nose:=asin(clampf(-basis.z.dot(up),-1.,1.))
    var bank:=absf(atan2(-basis.x.dot(up),basis.y.dot(up)))
    var forward:=-basis.z.dot(velocity)
    # Closing speed relative to the terrain matters more than airspeed.
    # A shallow pass, a recoverable belly slide and a hard impact are
    # distinct contacts. A second touch is never fatal just for being #2.
    var fast:=speed>minf(takeoff_speed*2.15,_profile.top_kmh*.95/3.6)
    var belly:=gear<.94 and not afloat
    var sink_limit:=11. if on_strip else 9.5
    if belly:sink_limit=6.2
    if fast:sink_limit=5.1
    if (sink>sink_limit or bank>.46 or nose<-.265 or nose>.53
        or forward< -1.5 or absf(velocity.dot(basis.x))>maxf(17.,speed*.47)):
        crashed=true
        return
    if fast or belly:
        var scrape:=sink<4.6 and bank<.32 and absf(nose)<.25
        if fast and not scrape:
            crashed=true
            return
        if (scrape and not gear_failure and speed>takeoff_speed*.84
            and (fast or not _skim_used)):
            brushed=true
            _skim_used=true
            position.y=ground+.22
            # Shed speed on each skim; bleed the normal component, not
            # the forward motion. A small lift gives time to pull away.
            velocity=velocity.slide(up)*(.88 if belly else .94)+up*clampf(2.6+sink*.29,2.4,4.2)
            _pitch_rate=maxf(0.,_pitch_rate)
            speed=(velocity-wind).length()
            return
    skidding=belly
    _skim_used=false
    position.y=ground
    # The first rollout sample must compare to actual touchdown height.
    _last_ground=ground
    airborne=false
    stalled=false
    _surface_up=up
    _probe_in=.06
    _low_speed_time=0.
    _roll_rate=0.
    _pitch_rate=0.
    _yaw_rate=0.
    _incidence=maxf(nose,0.)
    _path=Basis(Vector3.DOWN,atan2(-basis.z.x,basis.z.z))
    _tyre_slip=clampf(velocity.dot(_path.x),-6.,6.) if environment_gain>0. else 0.
    speed=maxf(0.,-velocity.dot(_path.z))
    velocity=-_path.z*speed+_path.x*_tyre_slip
