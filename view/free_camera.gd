extends Camera3D
## Cinematic camera anchors (east, altitude, south), targets, focal lengths.
const VIEWS := [
    [Vector3(-1,44,1800),Vector3(5,201,-600),33.],
    [Vector3(-1160,721,3030),Vector3(74,341,0),28.],
    [Vector3(472,65,1192),Vector3(120,130,515),27.],
    [Vector3(-2090,2520,4870),Vector3(200,0,-1400),25.],
    [Vector3(0,3,1420),Vector3(0,48,-600),25.],
]
var slot := 0
var velocity := Vector3.ZERO
var joystick := Vector2.ZERO
var climb := 0.0
var boost := false
var wanted_fov := 40.
@onready var terrain = $"../Map/Terrain"

func _ready() -> void:
    preset(0)

func preset(index: int) -> void:
    slot = posmod(index,VIEWS.size())
    var view: Array = VIEWS[slot]
    global_position = view[0]
    look_at(view[1])
    fov = rad_to_deg(2.*atan(10.125 / float(view[2])))
    wanted_fov = fov
    velocity = Vector3.ZERO

func turn(motion: Vector2) -> void:
    var angle := fov * PI / 180.0 / get_viewport().get_visible_rect().size.y
    rotation.y -= motion.x * angle * 1.6
    rotation.x = clampf(rotation.x-motion.y*angle*1.6,-1.558,1.558)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode >= KEY_1 and event.keycode <= KEY_5:
            preset(event.keycode-KEY_1)
        if event.keycode in [KEY_SPACE, KEY_TAB]:
            preset(slot+1)
        if event.keycode == KEY_HOME: preset(0)
    if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_RIGHT):
        turn(event.relative)
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_WHEEL_UP: wanted_fov = maxf(17.,wanted_fov-4.)
        if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: wanted_fov = minf(82.,wanted_fov+4.)

func _axis(negative: Key, positive: Key) -> float:
    return float(Input.is_physical_key_pressed(positive))-float(Input.is_physical_key_pressed(negative))

func _process(delta: float) -> void:
    var stick := joystick + Vector2(_axis(KEY_A,KEY_D),_axis(KEY_W,KEY_S))
    var vertical := climb+_axis(KEY_Q,KEY_E)
    var wish := (global_basis.x * stick.x + global_basis.z * stick.y + Vector3.UP*vertical).limit_length()
    var h: float = global_position.y - maxf(-12.,terrain.ground_height(global_position.x,global_position.z))
    var speed := clampf(28.+h*.46,28.,255.)
    if Input.is_key_pressed(KEY_SHIFT) or boost: speed = maxf(speed*2.7,210.)
    if Input.is_key_pressed(KEY_CTRL): speed *= .1
    velocity = velocity.lerp(wish*speed,1.-exp(-delta*7.))
    fov = lerpf(fov,wanted_fov,1.-exp(-delta*12.))
    if velocity.length_squared() < .0001: return
    var dest := global_position + velocity*minf(delta,.10)
    dest.x = clampf(dest.x,-29995.,29995.)
    dest.z = clampf(dest.z,-29995.,29995.)
    var ground: float = terrain.ground_height(dest.x,dest.z)
    dest.y = clampf(dest.y,maxf(-12.,ground)+2.5,9500.)
    global_position = dest
