extends RigidBody3D

signal crashed

const START := Transform3D(Basis.IDENTITY, Vector3(0, 0.061, 0))
const HOVER_THROTTLE := 0.40
var light_frame := false
var heavy_frame := false
const AIR_RESISTANCE := 0.024

var throttle: float = 0.0
# Порядок осей стиков и скоростей — крен, тангаж, рыскание.
var axes: Vector3 = Vector3.ZERO
var rates: Vector3 = Vector3(450, 450, 300)
var expo: float = 0.30
var sensitivity: float = 1.0
var enabled: bool = false:
    set(value):
        enabled = value
        freeze = not value

var terrain:Node3D
var _motor: float = 0.0
var _previous: Vector3 = Vector3.ZERO
var _incoming: Vector3 = Vector3.ZERO
var _crash_pending := false

func _ready() -> void:
    custom_integrator = true
    can_sleep = false
    continuous_cd = true
    max_contacts_reported = 8
    contact_monitor = true
    freeze = not enabled

func reset_flight() -> void:
    enabled = false
    _crash_pending = false
    throttle = 0.0
    axes = Vector3.ZERO
    _motor = 0.0
    _previous = Vector3.ZERO
    _incoming = Vector3.ZERO
    linear_velocity = Vector3.ZERO
    angular_velocity = Vector3.ZERO
    global_transform = START
    reset_physics_interpolation()

func drag_factor() -> float:
    if heavy_frame:return .023
    return 0.0145 if light_frame else 0.017

func airborne(at:Vector3,speed:float,yaw:float) -> void:
    # Задаём скорость и наклон только на первом кадре вылета.
    var g := float(ProjectSettings.get_setting("physics/3d/default_gravity"))
    var drag := drag_factor() * speed * speed / (1.0 - drag_factor() * speed / Engine.physics_ticks_per_second)
    var course := Basis(Vector3.UP,yaw)
    global_transform = Transform3D(course*Basis(Vector3.RIGHT, -atan2(drag,g)), at)
    throttle = HOVER_THROTTLE * Vector2(drag,g).length() / g
    _motor = throttle
    linear_velocity = course * Vector3.FORWARD * speed
    _incoming = linear_velocity
    _previous = linear_velocity
    reset_physics_interpolation()

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
    if not enabled or _crash_pending:
        return
    var attitude := state.transform.basis.orthonormalized()
    if _hard_contact(state, attitude.y):
        _crash_pending = true
        state.linear_velocity = Vector3.ZERO
        state.angular_velocity = Vector3.ZERO
        _finish_crash.call_deferred()
        return

    var dt := state.step
    var stick := axes.clampf(-1.0, 1.0)
    var shaped := stick.lerp(stick * stick * stick, clampf(expo, 0.0, 1.0))
    var command := shaped * rates * (PI / 180.0) * maxf(0.0, sensitivity)
    # Регулятор скорости вращения в осях корпуса. Горизонт не участвует.
    var target := Vector3(-command.y, -command.z, -command.x)
    var spin := attitude.transposed() * state.angular_velocity
    var response := 1.0 - exp(-dt / (.15 if heavy_frame else 0.047 if light_frame else 0.081))
    var yaw_response := 1.0 - exp(-dt / (.19 if heavy_frame else 0.072 if light_frame else 0.115))
    spin += (target - spin) * Vector3(response, yaw_response, response)
    state.angular_velocity = attitude * spin

    _motor += (clampf(throttle, 0.0, 1.0) - _motor) * (1.0 - exp(-dt / (.16 if heavy_frame else 0.055 if light_frame else 0.088)))
    var gravity := state.total_gravity
    var thrust := attitude.y * (gravity.length() * _motor / HOVER_THROTTLE)
    var velocity := state.linear_velocity + (gravity + thrust) * dt
    # Квадратичное сопротивление. Шаг не меняет знак скорости.
    var resistance := drag_factor()
    var travel := velocity.length() * dt
    velocity.x /= 1.0 + resistance * travel
    velocity.z /= 1.0 + resistance * travel
    velocity.y /= 1.0 + AIR_RESISTANCE * travel
    state.linear_velocity = velocity
    _previous = _incoming
    _incoming = velocity

func _hard_contact(state: PhysicsDirectBodyState3D, up: Vector3) -> bool:
    # У площадки единственный физический коллайдер. После перезапуска
    # в воздухе сервер может ещё один шаг хранить прошлый контакт с землёй.
    if state.get_contact_count() == 0:return false
    var floor_y:float = terrain.ground_y(state.transform.origin) if terrain else 0.0
    if state.transform.origin.y-floor_y > 0.35:
        return false
    # При непрерывной проверке столкновений движок иногда сообщает
    # контакт на шаг позже, когда скорость уже погашена.
    for i in state.get_contact_count():
        var normal := state.get_contact_local_normal(i).normalized()
        var other := state.get_contact_collider_velocity_at_position(i)
        if normal.y < 0.7 or up.dot(normal) < 0.70:
            return true
        for v: Vector3 in [_incoming, _previous]:
            var impact := v - other
            if -impact.dot(normal) > 2.5 or impact.slide(normal).length() > 4.0:
                return true
    return false

func _finish_crash() -> void:
    if not _crash_pending:
        return
    enabled = false
    crashed.emit()
