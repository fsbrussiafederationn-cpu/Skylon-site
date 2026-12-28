extends RefCounted
## Low-speed ground mode is temporary. It never writes to the flight profile.
## Keep indicated speed positive and move the wheels with signed velocity.
const LIMIT:=25./3.6
const PRESET:=.48
var active:=false
var reverse:=false
var signed_speed:=0.
var _steer:=0.
var _guide:=false

func reset():
    active=false
    reverse=false
    signed_speed=0.
    _steer=0.
    _guide=false

func available(g)->bool:
    if g.escort or g.player.is_rotor() or g.player.airborne or g.player.crashed:return false
    if g.phase=="taxi":return true
    return g.phase=="runway" and g.player.speed<=LIMIT+.001 and g._at_base(g.player.position)

func enter(g,guide:=false):
    if not available(g):return
    var p=g.player
    if g.phase=="taxi":
        # The intro and player physics have different roots. Transfer the
        # current pose before the next physics sample instead of snapping.
        var position:Vector3=p.position
        var heading:float=atan2(-p.basis.z.x,p.basis.z.z)
        var v:float=minf(LIMIT,p.speed)
        p.reset_runway(g.kind)
        p.position=position
        p.turn_course(heading)
        p.velocity=-p.basis.z*v
        p.speed=v
        p.stability_assist=g.assist
        g.phase="runway"
    _guide=guide
    active=true
    reverse=false
    _steer=0.
    signed_speed=p.speed
    g.throttle=0.
    g.hud.clear_input()
    g._say("Руление   ·   выбери направление")

func leave(g):
    if not active:return
    var p=g.player
    if signed_speed<-.05:
        g.throttle=0.
        g._say("Сначала остановись")
        return
    if _guide and g.up.has("world") and g.up.world.ops:g.up.world.ops.active=false
    reset()
    p.velocity=-p.basis.z*p.speed
    p.engine=minf(p.engine,.12)
    g.throttle=0.
    g.hud.clear_input()
    g._say("Обычная тяга")

func choose(g,back:bool):
    if not active:return
    # Brake through zero on a direction change. A second tap coasts to rest.
    g.throttle=0. if reverse==back and g.throttle>.01 else maxf(PRESET,g.throttle)
    reverse=back

func step(g,dt:float,stick:Vector2,turn:float,brake:bool):
    var p=g.player
    if brake or not p.fuel_power:g.throttle=0.
    var request:float=g.throttle*LIMIT*(-1. if reverse else 1.)
    var slowing:=signed_speed*request<0. or absf(request)<absf(signed_speed)
    signed_speed=move_toward(signed_speed,request,(6.2 if brake else 3.8 if slowing else 2.45)*dt)
    _steer=lerpf(_steer,clampf(turn+stick.x,-1.,1.),1.-exp(-dt*8.))
    var angle:=_steer*signed_speed*dt/29.
    var previous:Vector3=p.position
    p.turn_course(angle)
    var to:Vector3=previous-p.basis.z*signed_speed*dt
    to.y=g._ground(to)
    var blocked:bool=not g._at_base(to) or absf(to.y-previous.y)>.16
    if not blocked and absf(signed_speed)>.001:
        # Keep the nose or tail clear of hangars and other parked aircraft.
        var tip:Vector3=to-p.basis.z*signf(signed_speed)*g.Fleet.LENGTH[g.vehicle_id()]*.46
        blocked=g.region_world.hit_structure(to,tip)
    if blocked:
        p.turn_course(-angle)
        if absf(signed_speed)>.01:g._say("Нет проезда   ·   смени направление")
        signed_speed=0.
        g.throttle=0.
    else:p.position=to
    p.velocity=-p.basis.z*signed_speed
    p.speed=absf(signed_speed)
    p.engine=move_toward(p.engine,.1+.19*g.throttle if p.fuel_power else 0.,dt)
    p.brushed=false
    p._last_ground=p.position.y
    p._yaw_rate=0.
    p._path=p.basis
    p.heading=fposmod(atan2(-p.basis.z.x,p.basis.z.z),TAU)
