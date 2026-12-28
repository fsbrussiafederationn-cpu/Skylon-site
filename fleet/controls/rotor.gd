extends RefCounted
## Game rotorcraft. Cyclic and pedals change body rates. The disc follows
## the fuselage with lag, so tilting no longer sets a target ground velocity.
const Fleet=preload("res://fleet/catalog.gd")
const CLIMB:=.85
const DESCEND:=.32
const DETENT:=.025
const G:=9.81
# Independent game tuning, pitch / yaw / roll authority in degrees per second.
const RATES:=[Vector3(103.,73.,146.),Vector3(88.,62.,122.)]
var hold:=false
var manual:=false
var independent_pedals:=false
var _lift:=0.
var _rates:=Vector3.ZERO
var _disc:=Vector3.UP
var _last_bank:=1.
var _initial:=true

func reset(flying:bool):
    _lift=.5 if flying else 0.
    _rates=Vector3.ZERO
    _disc=Vector3.UP
    _last_bank=1.
    _initial=true
    hold=false
    manual=false

func action(key:String,g)->bool:
    if key not in ["gear","flap","acro","manual"]:return false
    if g.phase=="taxi":return true
    match key:
        "manual":
            manual=not manual
            hold=false
            g._say("Ручной режим  ·  Стик управляет вращением" if manual else "Стабилизация  ·  Стик задаёт наклон")
        "acro":
            if not g.player.airborne:
                g._say("Коснись «Набор» для взлёта")
                return true
            g.throttle=.5
            manual=false
            hold=true
        "gear", "flap":
            if key=="flap" and not g.player.airborne:
                g.throttle=0.
            else:
                var preset:=CLIMB if key=="gear" else DESCEND
                g.throttle=.5 if is_equal_approx(g.throttle,preset) else preset
            hold=false
    g.sound.cue("select")
    return true

# Shorten a tilt error in the local pitch/roll plane. Heading never sets
# orientation; it is only a reference for the assisted cyclic and display.
func _level(b:Basis,want:Vector3)->Vector3:
    var local:Vector3=b.transposed()*want
    var transverse:=Vector3(local.z,0.,-local.x)
    var sine:=transverse.length()
    if sine<.0005:
        return Vector3.FORWARD*_last_bank*PI if local.y<0. else Vector3.ZERO
    return transverse*(atan2(sine,local.y)/sine)

func _rotate(p,dt:float,stick:Vector2,pedals:float,agl:float,stop:bool,agile:bool):
    var b:Basis=p.basis
    var gain:=1. if agile else .84
    var authority:Vector3=RATES[0 if agile else 1]*(PI/180.)
    var sc:=stick.limit_length()
    var weight:=smoothstep(.12,2.4,agl)
    var speed_mix:=smoothstep(3.,52.,p.speed)
    var cmd:=Vector3(sc.y*authority.x,0.,-sc.x*authority.z)
    var turn:float=pedals*authority.y*(1.-speed_mix*.32)
    if absf(sc.x)>.05:_last_bank=signf(sc.x)
    if not manual or stop:
        var target_up:=Vector3.UP
        if stop:
            var damping:Vector3=Vector3(-p.velocity.x,0.,-p.velocity.z)
            target_up=(Vector3.UP+(damping*.109).limit_length(1.05)).normalized()
        else:
            var roll:float=sc.x*lerpf(.72,1.02,speed_mix)
            var pitch:float=sc.y*(.52 if sc.y>0. else .80)
            target_up=(Basis(Vector3.DOWN,p.heading)*Basis(Vector3.RIGHT,pitch)*Basis(Vector3.FORWARD,roll)).y
            if not independent_pedals:turn+=-b.x.y*.55*speed_mix*maxf(0.,b.y.y)
        var correct:=_level(b,target_up)*(4.7 if stop else 4.1)
        # A deliberate full lateral throw passes through inverted, even
        # with assistance. Forward travel remains gentle in this mode.
        var free:=0. if stop else smoothstep(.80,.98,absf(sc.x))*weight
        cmd=correct.clamp(-authority,authority).lerp(cmd,free)
    var rough:Vector3=p.disturbance+p.wake
    cmd+=Vector3(rough.x,0.,rough.z-p.wing_bias)
    cmd*=weight
    if manual and not stop:cmd.y=-turn
    var inertia:float=gain/sqrt(maxf(.65,p.mass_ratio))
    var ramp:=1.-exp(-dt*(9.6 if manual else 10.8)*inertia)
    _rates=_rates.lerp(cmd,ramp)
    var amount:=_rates.length()
    if amount>.000001:b=b*Basis(_rates/amount,dt*amount)
    if not manual or stop:
        b=Basis(Vector3.DOWN,turn*dt)*b
    p.basis=b.orthonormalized()
    p.pitch=asin(clampf(-p.basis.z.y,-1.,1.))
    if absf(p.basis.z.y)<.99999:
        p.roll=atan2(-p.basis.x.y,p.basis.y.y)
        p.heading=fposmod(atan2(-p.basis.z.x,p.basis.z.z),TAU)
    _disc=_disc.lerp(p.basis.y,1.-exp(-dt*12.5*inertia)).normalized()

func tick(p,dt:float,stick:Vector2,rudder:float,demand:float,brake:bool,ground:float):
    if _initial:
        _disc=p.basis.y
        _initial=false
    p.brushed=false
    p.gear=1.
    p.flap=0.
    if stick.length_squared()>.008 or absf(demand-.5)>DETENT or not p.fuel_power:hold=false
    # Keep angular damping and ground contact consistent on 30/60/120 Hz.
    var steps:=clampi(ceili(dt*120.-.00001),1,12)
    for i in steps:
        _step(p,dt/steps,stick,rudder,demand,brake,ground)
        if p.crashed:break

func _step(p,dt:float,stick:Vector2,rudder:float,demand:float,brake:bool,ground:float):
    var agile:bool=p.airframe==3
    var stop:=hold or brake
    var assisted:=not manual or stop
    var agl:float=p.position.y-ground
    var neutral:=absf(demand-.5)<=DETENT and assisted
    _lift=lerpf(_lift,.5 if neutral else demand,1.-exp(-dt*(4.6 if agile else 3.9)))
    var target_engine:float=clampf(_lift+stick.length()*.28,.47 if p.airborne else 0.,p.engine_ceiling) if p.fuel_power else 0.
    p.engine=lerpf(p.engine,target_engine,1.-exp(-dt*3.1))
    if not p.airborne:
        if ground<=p.WATER_LEVEL+.01:
            p.crashed=true
            return
        p.position.y=ground
        if _lift>.525 and demand>.5 and not brake:p.airborne=true
        else:
            p.velocity=Vector3.ZERO
            p.speed=0.
            return
    _rotate(p,dt,stick,rudder,agl,stop,agile)
    var top:float=Fleet.TOP_KMH[p.airframe]/3.6
    var drift:Vector3=p.wind*minf(1.,p.environment_gain)*(.24 if assisted else .68)
    var horizontal:=Vector3(p.velocity.x,0.,p.velocity.z)
    var air:=horizontal-Vector3(drift.x,0.,drift.z)
    var side:=air.dot(p.basis.x)
    var forward:float=-air.dot(p.basis.z)
    var mass:float=maxf(.72,p.mass_ratio)
    var lift_axis:=clampf(_disc.y,-1.,1.)
    var power:float=clampf(p.engine_ceiling,0.,1.) if p.fuel_power else 0.
    # Lift follows the disc. Assisted collective compensates modest bank;
    # neither mode can hover upside down. No automatic vertical teleport.
    var buoyancy:=smoothstep(.37,.69,lift_axis) if assisted else 0.
    var collective:float=G*(1.+(_lift-.5)*1.78)*power/mass
    var airflow:=smoothstep(3.,32.,air.length())
    var cushion:=1.-smoothstep(.35,6.,agl)
    if not assisted:collective*=1.+.052*airflow+.076*cushion
    var support:=lerpf(collective,(G+(_lift-.5)*12.)*power/maxf(lift_axis,.66),buoyancy)
    var accel:=Vector3(_disc.x,0.,_disc.z)*support
    var drag:=air*(.012+.088*pow(minf(2.,air.length()/top),2.))
    drag+=p.basis.x*side*(.04+absf(side)*.002)
    if forward<0.:drag-=p.basis.z*forward*.12
    if stop:drag+=horizontal*.68
    horizontal=(horizontal+Vector3(accel.x-drag.x,0,accel.z-drag.z)*dt).limit_length(top)
    if stop and horizontal.length_squared()<.0009:horizontal=Vector3.ZERO
    var vy:float=p.velocity.y
    var vertical:=support*lift_axis-G-vy*(.16+.013*absf(vy))
    if assisted and p.fuel_power:
        var target:=(_lift-.5)*(39. if agile else 35.)
        if neutral and absf(_lift-.5)<.004:target=0.
        if demand>.15 and target<0.:target=maxf(target,-1.7-maxf(0.,agl)*.56)
        if not neutral and not stop:target+=drift.y*.46
        var strength:=12.5 if agile else 10.
        var control:=clampf((target-vy)*4.7,-strength,strength)
        vertical=lerpf(vertical,control,buoyancy)
    vy+=vertical*dt
    if neutral and buoyancy>.999 and p.fuel_power and absf(vy)<.071:vy=0.
    p.velocity=horizontal+Vector3.UP*vy
    p.speed=p.velocity.length()
    p.position+=p.velocity*dt
    if agl>4.+p.speed*dt:return
    var surface:float=p._height_at(p.position,ground)
    if p.position.y>surface:return
    var up:Vector3=p._support(surface)
    if up==Vector3.ZERO or surface-p.position.y>1.5 or -p.velocity.dot(up)>6.8 or horizontal.length()>13. or p.basis.y.dot(up)<.94:
        p.crashed=true
    else:
        p.position.y=surface
        p.airborne=false
        p.pitch=0.
        p.roll=0.
        p.basis=Basis.looking_at((-p.basis.z).slide(up).normalized(),up)
        _disc=up
        _rates=Vector3.ZERO
        hold=false
    p.velocity=Vector3.ZERO
    p.speed=0.
