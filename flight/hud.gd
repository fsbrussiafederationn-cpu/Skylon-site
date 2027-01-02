extends Control
## Canvas coordinates are virtual pixels. The simulation owns throttle and
## action cooldowns. Each finger holds exactly one control until release.
const RotorUI:=preload("res://fleet/controls/gauges.gd")
const Fleet:=preload("res://fleet/catalog.gd")
const OPTIONS := [
    "Авиагоризонт", "Вектор траектории", "Перегрузка G", "Угол атаки",
    "Указатель на ВПП", "Опасная высота", "Вариометр самолёта",
    "Повышенный контраст", "Затухание кнопок", "Время в воздухе"
]
enum { HORIZON, VECTOR, LOAD, INCIDENCE, RUNWAY, TERRAIN, VARIO, CONTRAST, FADE, CLOCK }
const GOLD := Color("ffcb69")
const WHITE := Color("f6f9ff")
const DIM := Color("c1cfdb")
const EDGE := Color("c5dcf46a")
const HOT := Color("ff956f")
const FONT := preload("res://fonts/NotoSansDisplay.ttf")
const ICONS := {
    "chart":preload("res://lobby/icons/compass.svg"),
    "camera":preload("res://lobby/icons/camera.svg"),
    "left":preload("res://lobby/icons/chevron-left.svg"),
    "right":preload("res://lobby/icons/chevron-right.svg"),
    "skip":preload("res://lobby/icons/chevrons-right.svg"),
    "speed":preload("res://lobby/icons/gauge.svg"),
    "alt":preload("res://lobby/icons/square-arrow-up.svg"),
    "score":preload("res://lobby/icons/trophy.svg"),
    "taxi":preload("res://lobby/icons/plane.svg"),
    "tag":preload("res://lobby/icons/crosshair.svg"),
    "flare":preload("res://lobby/icons/orbit.svg")
}
var game
var contacts=preload("res://flight/contact_labels.gd").new()
var motion_dot=preload("res://flight/contact_dot.gd").new()
var _settings:Array=[]
var _instruments_rect:=Rect2()
var _alert_rect:=Rect2()
var _daylight:=false
var _button_alpha:=1.
var _fade:=1.
var _idle:=0.
var _load:=1.
var _initialized:=false
var _previous_v:=Vector3.ZERO
var _terrain_alert:=false
var _terrain_ahead:=false
var _terrain_refresh:=0.
var _alert_time:=0.
var stick := Vector2.ZERO
var round_drag:=Vector2.ZERO
var _drag_origin:=Vector2.ZERO
var rudder := 0.
var brake := false
var looking := false
var look := Vector2.ZERO
var _last_look := Vector2.ZERO
# "looking" is touch ownership. The last commanded angle must outlive
# the touch, including a complete flick between two physics frames.
const LOOK_DELAY:=20.
const LOOK_HOME:=.68
var _look_idle:=0.
var _look_from:=Vector2.ZERO
var _look_moved:=false
var _look_start:=0
var _face := FontVariation.new()
var _held := {}
var _buttons := {}
var _pad := Vector2.ZERO
var _contact:=Vector2.ZERO
var _throttle_anchor:=Vector2.ZERO
var _last_tap:=-1000
var _last_spot:=Vector2.ZERO
var _neutral:=Vector2.ZERO
var _pad_finger:=false
var _pedal_axis:=0.0
var _fire_origin:=Vector2.ZERO
var _fire_held:=false
func _rotor_display()->bool:
    return game!=null and game.has_method("vehicle_id") and Fleet.rotor(game.vehicle_id())

func _option6(k:String,fallback=false):
    if game!=null and game.get("up")!=null and game.up.has("mobile"):
        return game.up.mobile.prefs.get(k,fallback)
    return fallback
var _unit:=1.
var _speed_center:=Vector2.ZERO
var _height_center:=Vector2.ZERO
var _ammo_rect:=Rect2()
var _area := Rect2()
var _defaults := {}
var _reserved: Array[Rect2] = []
const STICK_TRAVEL := 76.
const PADDING := 5.


func _ready() -> void:
    if game and is_instance_valid(game.get("traffic")):contacts.setup(game.traffic)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _flight_font.base_font=FONT
    _strong.base_font=FONT
    _flight_font.variation_opentype={0x77676874:435.,0x77647468:90.}
    _strong.variation_opentype={0x77676874:615.,0x77647468:92.}
    _face.base_font = FONT
    _face.variation_opentype = { 0x77676874:650., 0x77647468:92. }
    if game:_sync_options()
    resized.connect(_layout)
    _layout()

func _layout() -> void:
    clear_input()
    _build_defaults()
    _apply_layout(game.layout if game else {})

var plot=preload("res://flight/air_plot.gd").new()
var _plot_rect:=Rect2()
var _mini_rect:=Rect2()
var _monitor_rect:=Rect2()
var system_tray:=Rect2()
var _diagnostics:=Rect2()
var _telemetry:=Rect2()
var _opacity:Dictionary={}
var _look_gain:=1.

func _build_defaults() -> void:
    _area = Rect2(Vector2.ZERO,size)
    if OS.has_feature("mobile"):
        var screen := Vector2(DisplayServer.window_get_size())
        var safe := Rect2(DisplayServer.get_display_safe_area())
        if safe.has_area() and screen.x > 0 and screen.y > 0:
            var ratio := size/screen
            var clipped := _area.intersection(Rect2(safe.position*ratio,safe.size*ratio))
            if clipped.has_area(): _area = clipped
    # Leave the whole perimeter usable on notched screens. The side and
    # bottom clusters are anchored to the safe rectangle, not a 16:9 crop.
    _area=_area.grow_individual(-17.,-6.,-17.,-17.)
    var a:=_area.position
    var b:=_area.end
    var mid:=_area.get_center().x
    _unit=minf((_area.size.x+34.)/1280.,(_area.size.y+23.)/587.)
    var u:=_unit
    var lower:=b.y-56.*u
    var left:=a.x+267.*u
    var header:=a.y+24.*u
    var runway:bool=game!=null and game.get("range_mode")==true and not has_method("_tool")
    var rad:=_box(Vector2(a.x+85.*u,a.y+79.*u),120,120)
    _pad=Vector2(a.x+80.*u,b.y-93.*u)
    _speed_center=Vector2(a.x+259.*u,a.y+_area.size.y*.41)
    _height_center=Vector2(b.x-259.*u,_speed_center.y)
    _ammo_rect=Rect2(b.x-187.*u,a.y+55.*u,182.*u,83.*u if game and game.get("comet_view") else 54.*u)
    var rail_top:=a.y+_area.size.y*.329
    var rail_end:=b.y-58.*u+23.
    _defaults={
        "stick":_box(_pad,146,146),
        "chart":_box(Vector2(rad.get_center().x,rad.end.y+32.*u),165,51),
        "acro":_box(Vector2(b.x-(323. if runway else 267.)*u,header),50,48),
        "gear":_box(Vector2(mid-119.*u,lower),98,81),
        "flap":_box(Vector2(mid,lower),125,81),
        "brake":_box(Vector2(mid+124.*u,lower),103,81),
        "pause":_box(Vector2(b.x-26.*u,header),50,48),
        "camera":_box(Vector2(b.x-86.*u,header),50,48),
        "skip":Rect2(b.x-214,b.y-64,214,64),
        "left":_box(Vector2(left-59.*u,lower),60,66),
        "right":_box(Vector2(left+59.*u,lower),60,66),
        "throttle":Rect2(b.x-82.*u,rail_top,76.*u,rail_end-rail_top),
        "tag":_box(Vector2(b.x-153.*u,b.y-70.*u),92,98),
        "flare":_box(Vector2(b.x-153.*u,b.y-161.*u),104,71)
    }
    # The side monitor is the range-only use of the countermeasure slot.
    # A moved slot keeps its original size and its stored position.
    if runway and not game.layout.has("flare"):
        _defaults.flare=_box(Vector2(b.x-146.*u,header),48,48)
    if _rotor_display():
        _defaults["manual"]=_box(Vector2(rad.get_center().x,rad.end.y+94.*u),161,52)
    if game and game.get("condition")!=null:
        if game.show_state or has_method("_tool"):
            _defaults["status"]=_box(Vector2(left,lower),46,66)
        _defaults["pulse"]=_box(Vector2(b.x-266.*u,b.y-65.*u),110,105)
        if game.get("comet_view")!=null or has_method("_tool"):
            _defaults["watch"]=_box(Vector2(b.x-263.*u,b.y-161.*u),98,71)
            _defaults["cycle"]=_box(Vector2(b.x-363.*u,b.y-161.*u),88,71)
        _look_gain=game.look_gain/100.
        _opacity=game.hud_opacity
    # The first six slots are used by the instructor, contact labels, route
    # messages, camera and the editor. Keep their roles stable on resize.
    var band:=minf(474.*u,_area.size.x-410.*u)
    _reserved.assign([
        Rect2(mid-270.*u,a.y,521.*u,50.*u),
        Rect2(mid-band*.5,a.y+52.*u,band,46.*u),
        _box(Vector2(mid,a.y+128.*u),646,55),
        rad,
        _box(Vector2(mid,b.y-138.*u),404,50),
        Rect2(size*.5-Vector2(146.,84.),Vector2(292.,168.)),
        _box(_speed_center+Vector2(0,21.*u),132,209),
        _box(_height_center+Vector2(0,21.*u),132,209),
        _ammo_rect,
        _box(Vector2(mid,size.y*.375),238,65),
        Rect2(objective_corner(),Vector2(192,58))
    ])

func _box(center:Vector2,w:float,h:float)->Rect2:
    var span:=Vector2(w,h)*_unit
    return Rect2((center-span*.5).round(),span.round())

func _sight()->Vector2:
    # Combat aiming uses the optical centre. On the runway lift the
    # reference off the fuselage, and ease it home during rotation.
    var center:=size*.5
    if not game or not game.get("player") or game.get("altitude")==null:return center
    var mix:=smoothstep(0.,65.,float(game.get("altitude")))
    center.y-=size.y*.125*(1.-mix)
    return center

func _normal(key:String,r:Rect2) -> Vector2:
    var range_xy:=(_area.size-Vector2(_defaults[key].size)).max(Vector2.ONE)
    return ((r.get_center()-_defaults[key].size*.5-_area.position)/range_xy).clamp(Vector2.ZERO,Vector2.ONE)

func _fit(r:Rect2) -> Rect2:
    r.position=r.position.round().clamp(_area.position,(_area.end-r.size).max(_area.position))
    return r

func _valid(key:String,r:Rect2) -> bool:
    var padded:=r.grow(PADDING)
    if key=="skip":
        # Auto taxi draws only a heading, the handover and pause controls.
        if padded.intersects(Rect2(_area.position,Vector2(244,58))):return false
    else:
        for block in _reserved:
            if block.intersects(padded):return false
    for other in _buttons:
        # Only pause is shared by the taxi and flight layouts.
        if key==other: continue
        if key=="skip" and other!="pause":continue
        if other=="skip" and key!="pause":continue
        if padded.intersects(_buttons[other]): return false
    return _area.grow(.5).encloses(r)

func _reflow(key:String,r:Rect2) -> Rect2:
    # Preserve the nearest usable slot on a different aspect ratio or cutout.
    if _valid(key,r):return r
    var best:=Rect2()
    var distance:=INF
    for y in range(0,int(_area.size.y-r.size.y)+16,16):
        for x in range(0,int(_area.size.x-r.size.x)+16,16):
            var at:=_fit(Rect2(_area.position+Vector2(x,y),r.size))
            var d:=r.position.distance_squared_to(at.position)
            if d<distance and _valid(key,at):
                distance=d
                best=at
    return best

const BUTTON_MIN:=75
const BUTTON_MAX:=155

func _sizes()->Dictionary:
    return game.hud_scales if game and game.get("hud_scales") is Dictionary else {}

func _apply_layout(layout:Dictionary) -> void:
    _buttons=_defaults.duplicate()
    var fit_later:Array=[]
    var sizes:=_sizes()
    for key in _defaults:
        if key in ["manual","status","pulse","watch","cycle"] or sizes.get(key,100)!=100:
            fit_later.append(key)
            _buttons.erase(key)
    # Remove all moved keys first, so an exchanged pair can occupy each
    # other's original slots. Do not trust the contents of a saved profile.
    var moved: Array[String]=[]
    for key in _defaults:
        var uv=layout.get(key)
        if not key in fit_later and uv is Vector2 and uv.is_finite():
            moved.append(key)
            _buttons.erase(key)
    for key in moved:
        var r:Rect2=_defaults[key]
        var uv:Vector2=layout[key]
        r.position=_area.position+(_area.size-r.size)*uv.clamp(Vector2.ZERO,Vector2.ONE)
        r=_reflow(key,_fit(r))
        if not r.has_area():
            _buttons=_defaults.duplicate()
            break
        _buttons[key]=r
    for key in fit_later:
        var seed:Rect2=_defaults[key]
        _buttons.erase(key)
        var r:=seed
        var uv=layout.get(key)
        if uv is Vector2 and uv.is_finite():
            r.position=_area.position+(_area.size-r.size)*uv.clamp(Vector2.ZERO,Vector2.ONE)
        var anchor:=r.get_center()
        var pct=sizes.get(key,100)
        var factor:=clampi(pct if pct is int else 100,BUTTON_MIN,BUTTON_MAX)
        var target:=Rect2()
        while factor>=BUTTON_MIN:
            r.size=(seed.size*(factor*.01)).round()
            # Size the throttle handle sideways. Keep a long travel at
            # every setting, otherwise fine adjustments become impossible.
            if key=="throttle":r.size.y=seed.size.y
            r.position=anchor-r.size*.5
            target=_reflow(key,_fit(r))
            if target.has_area():break
            factor-=5
        if not target.has_area():
            _buttons=_defaults.duplicate()
            break
        _buttons[key]=target
    _pad=_buttons.stick.get_center()
    _plot_rect=Rect2()
    _mini_rect=Rect2()
    _monitor_rect=Rect2()
    _telemetry=Rect2()
    _diagnostics=Rect2()
    system_tray=Rect2()
    if game and game.get("condition")!=null and not has_method("_tool"):
        _plot_rect=_reserved[3]
        var a:=_area.position
        var b:=_area.end
        var u:=_unit
        if game.get("sortie") and game.sortie.live:
            var offset:=207. if game.get("range_mode")==true else 147.
            for span in [109.,96.,88.]:
                system_tray=_instrument(_box(Vector2(b.x-(offset+29.)*u,a.y+24.*u),span,48))
                if system_tray.has_area():break
        if game.map_scale>0 and not game.get("escort"):
            _mini_rect=_instrument(Rect2(b.x-136.,a.y+118.*u,128,128))
        if game.simulation!=0:
            _telemetry=_instrument(_box(a+Vector2(257.,74.)*u,157.,30.))
        if game.show_chart:_diagnostics=_instrument(Rect2(a+Vector2(170.,90.)*u,Vector2(210,66)))
        if game.get("range_mode")==true:
            for dims in [Vector2(186.,107.),Vector2(160.,92.),Vector2(144.,83.)]:
                _monitor_rect=_instrument(Rect2(a+Vector2(0.,222.)*u,(dims*u).round()))
                if _monitor_rect.has_area():break

func _instrument(box:Rect2)->Rect2:
    var rect:=_reflow("",box)
    if rect.has_area():_reserved.append(rect)
    return rect

func _alpha(key:String)->float:
    return clampf(float(_opacity.get(key,100))*.01,.3,1.)

func center_view():
    _look_idle=0.
    look=Vector2.ZERO
    _look_from=Vector2.ZERO

func advance_look(dt:float):
    if looking or look==Vector2.ZERO:return
    if _option6("fixed"):
        _look_idle=0.
        return
    _look_idle+=dt
    if _look_idle<=LOOK_DELAY:return
    if _look_idle>=LOOK_DELAY+LOOK_HOME:
        center_view()
        return
    if _look_from==Vector2.ZERO:_look_from=look
    look=_look_from*(1.-smoothstep(LOOK_DELAY,LOOK_DELAY+LOOK_HOME,_look_idle))

func clear_input(keep_angle:=false) -> void:
    _idle=0.
    _button_alpha=1.
    _initialized=false
    _terrain_alert=false
    _terrain_ahead=false
    _terrain_refresh=0.
    _held.clear()
    _fire_held=false
    if game and game.get("pulses") and game.pulses.has_method("relax"):game.pulses.relax()
    round_drag=Vector2.ZERO
    if game and game.get("comet_view")!=null:game.comet_view.cancel()
    _pad_finger=false
    _pedal_axis=0.
    _last_tap=-1000
    looking=false
    _look_moved=false
    if not keep_angle:center_view()
    stick = Vector2.ZERO
    rudder = 0.
    brake = false

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        clear_input()

func _throw_radius()->float:
    return STICK_TRAVEL*_buttons.stick.size.x/_defaults.stick.size.x

func _joined_pedals()->bool:
    if not _option6("slide",true) or self.has_method("_tool"):return false
    var a:Rect2=_buttons.left
    var b:Rect2=_buttons.right
    # Custom layouts may put the two pedals far apart. Never cover other
    # controls or swallow view drags across the gap between them.
    if absf(a.get_center().y-b.get_center().y)>5. or absf(a.size.y-b.size.y)>6.:return false
    if b.position.x<a.end.x or b.position.x-a.end.x>68.*_unit:return false
    var both:=a.merge(b)
    for k in _buttons:
        if k in ["left","right","skip"]:continue
        if k=="status" and both.get_center().distance_to(_buttons[k].get_center())<4.:continue
        if _buttons[k].intersects(both):return false
    return true

func _taxi_option()->bool:
    return game and game.get("ground_drive")!=null and (game.ground_drive.active or game.ground_drive.available(game))

func _driving()->bool:
    return game and game.get("ground_drive")!=null and game.ground_drive.active

func _taxi_rect()->Rect2:
    var at:=_area.position.x if _buttons.skip.get_center().x>_area.get_center().x else _area.end.x-250.
    return Rect2(at,_area.end.y-64,250,64)

func _hit(p: Vector2) -> String:
    if game.get("sortie") and game.sortie.live and game.sortie.live.crew.step<3:
        if _buttons.pause.has_point(p):return "pause"
        return "power" if game.sortie.live.crew.rectangle(self).has_point(p) else ""
    if game.get("sortie") and game.sortie.live and game.condition.expanded>0.:
        var panel_key:String=game.sortie.live.checklist.hit(self,p)
        if not panel_key.is_empty():return panel_key
    if game.get("sortie") and game.sortie.live and game.sortie.live.rescue:
        var strip_key:String=game.sortie.live.rescue.hit(self,p)
        if not strip_key.is_empty():return strip_key
    if game.phase!="taxi" and system_tray.has_area() and system_tray.has_point(p):
        return "systems" if p.x<system_tray.position.x+.49*system_tray.size.x else "quick"
    if game.phase == "taxi":
        if _taxi_option() and _taxi_rect().has_point(p):return "taxi_control"
        for key in ["pause","skip"]:
            if _buttons[key].has_point(p): return key
        return ""
    if _taxi_option() and _buttons.acro.has_point(p):return "taxi_control"
    if _driving():
        if _buttons.gear.has_point(p):return "taxi_back"
        if _buttons.flap.has_point(p):return "taxi_forward"
    if _mini_rect.has_point(p):return "mini"
    if game.get("sector") and _ammo_rect.has_point(p):return "domain"
    if _plot_rect.has_point(p) and p.distance_to(_plot_rect.get_center())<=_plot_rect.size.x*.5:return "chart"
    if _buttons.has("status") and _buttons.status.has_point(p):return "status"
    if _joined_pedals() and _buttons.left.merge(_buttons.right).has_point(p):return "pedal"
    if p.distance_to(_pad) < _buttons.stick.size.x*.5: return "stick"
    for key in _buttons:
        if key in ["skip","stick"]: continue
        if _driving() and key in ["tag","pulse","cycle","watch","flare"]:continue
        if key=="cycle" and not _multiple():continue
        if game.kind==2 and game.vehicle_id() not in [15,16] and key in ["gear","flap"]: continue
        if key=="tag" and game.get("range_mode")==true and _buttons[key].has_point(p):return "drop"
        if key=="flare" and _monitor_rect.has_area() and _buttons[key].has_point(p):return "side"
        if game.free_flight and key in ["tag","flare"]: continue
        if _buttons[key].has_point(p): return key
    # Preserve the old outer thumb travel at the bottom of the smaller pad,
    # after checking real buttons so a custom layout always takes precedence.
    if not _area.has_point(p):return ""
    if p.distance_to(_pad)<=maxf(_throw_radius()*1.23,_buttons.stick.size.x*.54):return "stick"
    # A few forgiving pixels around the fire pad only in empty space.
    # An explicit neighbouring button always owns its whole hit area.
    if (_buttons.has("pulse") and not _driving() and not game.get("escort")
        and _buttons.pulse.grow(12.*_unit).has_point(p)):return "pulse"
    # The thinner arrow artwork still has a thumb-sized outer edge. Real
    # controls win in a custom layout, including the centre status button.
    var pad:=10.*_unit
    if _buttons.left.grow_individual(pad,0.,0.,0.).has_point(p):
        return "pedal" if _joined_pedals() else "left"
    if _buttons.right.grow_individual(0.,0.,pad,0.).has_point(p):
        return "pedal" if _joined_pedals() else "right"
    return "orbit"

func _input(event: InputEvent) -> void:
    if not visible or not is_visible_in_tree() or game == null: return
    if game.paused or game.phase not in ["taxi","runway","flight"]: return
    var id := -1
    var down := false
    var up := false
    if event is InputEventScreenTouch:
        id = event.index
        down = event.pressed and not event.canceled
        up = not down
    elif event is InputEventScreenDrag:
        id = event.index
    elif event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
        down = event.pressed
        up = not down
    elif not event is InputEventMouseMotion:
        return
    var p: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
    _idle=0.
    _button_alpha=1.
    if down:
        if game.get("hidden_ui")==true:
            game.action("clean")
            get_viewport().set_input_as_handled()
            return
        if _option6("palm",true) and (p.x<7 or p.x>size.x-7) and event is InputEventScreenTouch:return
        var key := _hit(p)
        if key=="orbit" and _option6("float") and p.distance_to(_pad)<_buttons.stick.size.x*.85:
            key="stick"
        if key=="stick" and not key in _held.values():
            _pad_finger=true
            _neutral=p if _option6("float") else _pad
        if key.is_empty() or key in _held.values(): return
        _held[id] = key
    if not _held.has(id): return
    get_viewport().set_input_as_handled()
    var name_key: String = _held[id]
    if name_key=="pulse" and not game.get("escort") and game.get("pulses"):
        if down:
            _fire_origin=p
            _fire_held=true
            game.pulses.tap()
        elif up:
            _fire_held=false
            _held.erase(id)
            game.pulses.aim(Vector2.ZERO)
            if event is InputEventScreenTouch and event.canceled:game.pulses.relax()
        elif _option6("fire_drag",true):
            # Dead band for thumb tremor. Small corrections have a softer
            # gain; retaining touch ownership permits dragging off the pad.
            var v:Vector2=(p-_fire_origin)/maxf(44.,minf(92.*_unit,_buttons.pulse.size.x*.78))
            var x:=clampf((v.length()-.062)/.938,0.,1.)
            game.pulses.aim(v.normalized()*x*(.58+.42*x))
        return
    if name_key=="tag":
        if down:_drag_origin=p
        if up:round_drag=Vector2.ZERO
        elif _hand_flying():
            round_drag=((p-_drag_origin)/maxf(24.,_buttons.tag.size.x*.54)).limit_length()
            return
    if name_key=="tag" and not down and not up and not _buttons.tag.grow(14.).has_point(p):
        _held.erase(id)
        return
    if name_key=="mini" and game.get("minimap")!=null and (down or up):
        if up:_held.erase(id)
        game.minimap.touch(game,down,(event is InputEventScreenTouch and event.canceled) or not _mini_rect.has_point(p))
        return
    if name_key.begins_with("rescue/"):
        if up:
            _held.erase(id)
            if not (event is InputEventScreenTouch and event.canceled) and _hit(p)==name_key:
                game.sortie.live.rescue.choose(name_key.right(1).to_int())
        return
    if name_key.begins_with("panel/"):
        if up:
            _held.erase(id)
            if not (event is InputEventScreenTouch and event.canceled) and _hit(p)==name_key:
                game.sortie.live.checklist.press(name_key.substr(6))
        return
    if name_key=="status" and not _joined_pedals() and game.get("sortie") and game.sortie.live:
        if up:
            _held.erase(id)
            if _buttons.status.has_point(p) and not (event is InputEventScreenTouch and event.canceled):game.sortie.live.checklist.silhouette(self,p)
        return
    if name_key=="status" and _joined_pedals():
        # A tap checks the aircraft. A slide across the central silhouette
        # is still one continuous pedal movement, including a neutral start.
        if down:return
        if not up and not "pedal" in _held.values() and absf(p.x-_buttons.status.get_center().x)>7.:
            _held[id]="pedal"
            name_key="pedal"
        elif up and _buttons.status.has_point(p) and not (event is InputEventScreenTouch and event.canceled):
            if game.get("sortie") and game.sortie.live:game.sortie.live.checklist.silhouette(self,p)
            else:game.action("status")
    if up:
        _held.erase(id)
        if name_key=="pedal":_pedal_axis=0.
        if name_key == "stick":
            stick=Vector2.ZERO
            _pad_finger=false
        if name_key == "orbit":
            looking=false
            _look_idle=0.
            var now:=Time.get_ticks_msec()
            var tap:=not _look_moved and now-_look_start<340 and p.distance_to(_contact)<18.
            if tap and not (event is InputEventScreenTouch and event.canceled):
                if _option6("reset",true) and now-_last_tap<340 and p.distance_to(_last_spot)<52.:
                    center_view()
                    if game.get("sortie") and game.sortie.live:game.sortie.live.eyes.head=Vector2.ZERO
                    _last_tap=-1000
                else:
                    if game.get("sortie") and game.sortie.live and _option6("reset",true):
                        game.sortie.live.rig.designate(p)
                    _last_tap=now
                    _last_spot=p
            else:_last_tap=-1000
    elif name_key == "orbit":
        if down:
            _last_look=p
            _contact=p
            looking=true
            _look_start=Time.get_ticks_msec()
            _look_moved=false
            # A second swipe continues from the first swipe's target.
            # Interrupt an automatic return at the displayed angle instead.
            if _look_idle>LOOK_DELAY or look==Vector2.ZERO:
                look=game.looking
                if game.get("sortie") and game.sortie.live and game.sortie.live.eyes.twin:
                    look-=game.sortie.live.eyes.head
            _look_idle=0.
            _look_from=Vector2.ZERO
        else:
            # A view gesture is a head turn, independent of flight-stick
            # pitch and of whether the current aircraft is inverted.
            if p.distance_squared_to(_contact)>144.:_look_moved=true
            var delta:Vector2=(p-_last_look)*_look_gain
            _last_look=p
            look.x-=delta.x*.008
            var vertical:float=delta.y*(-1. if _option6("reverse_view_y") else 1.)
            look.y=clampf(look.y+vertical*.006,-1.48,1.38)
            # Wrap both values together, to avoid a whole extra turn on release.
            var wrap:=look.x-wrapf(look.x,-PI,PI)
            look.x-=wrap
            game.looking.x-=wrap
    elif name_key == "stick":
        var v:Vector2 = (p-(_neutral if _pad_finger else _pad))/(_throw_radius())
        var travel:=clampf((v.length()-.055)/.945,0.,1.)
        # Finer correction around the centre without losing full deflection.
        stick = v.normalized()*travel*lerpf(.72,1.,smoothstep(.0,.90,travel))
        if game.get("up")!=null and game.up.has("mobile"):stick=game.up.mobile.shape(stick)
    elif name_key=="pedal":
        var axis:Rect2=_buttons.left.merge(_buttons.right)
        var offset:=clampf((p.x-axis.get_center().x)/(.405*axis.size.x),-1.,1.)
        var response:=maxf(0.,absf(offset)-.045)/.955
        _pedal_axis=signf(offset)*lerpf(response,response*response,.24)
    elif name_key == "throttle":
        var r: Rect2 = _buttons.throttle
        if not down and absf(p.x-r.get_center().x)>r.size.x*.72 and _option6("fine",true):
            game.throttle=clampf(game.throttle+(_throttle_anchor.y-p.y)/(r.size.y-93.)*.21,0.,1.)
        else:game.throttle = clampf((r.end.y-23.-p.y)/(r.size.y-93.),0.,1.)
        # A tap near the midpoint engages level flight. Do not lose fine
        # drag increments out of the detent in precision mode.
        if _rotor_display() and down and absf(game.throttle-.5)<.055:game.throttle=.5
        _throttle_anchor=p
    elif down and name_key=="pulse" and game.get("escort"):
        game.action("station")
    elif down and name_key in ["systems","quick"]:
        game.action(name_key)
        return
    elif down and name_key in ["power","domain","taxi_control","taxi_back","taxi_forward","cycle","side","manual","camera","pause","skip","tag","watch","flare","gear","flap","acro","chart","status","drop","mini"]:
        game.action(name_key)
    rudder = _pedal_axis+float(_held.values().has("right")) - float(_held.values().has("left"))
    brake = "brake" in _held.values()

func _icon(key: String, p: Vector2, width: int, color: Color = WHITE) -> void:
    draw_texture_rect(ICONS[key],Rect2((p-Vector2.ONE*width*.5).round(),Vector2.ONE*width),false,_ink(color))

func _width(s: String, px: int) -> float:
    return _face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x

func _text(s: String, p: Vector2, px: int, color: Color = WHITE) -> void:
    if px<=22:
        var ratio:=float(_option6("text",100))*.01
        if ratio!=1.:px=maxi(13,roundi(px*ratio))
    var offset := Vector2(-_width(s,px),_face.get_ascent(px)-_face.get_descent(px))*.5
    var pos := (p+offset).round()
    draw_string(_face,pos+Vector2(1,1),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,_ink(Color(0,0,0,.49)))
    draw_string(_face,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,_ink(WHITE if _on(CONTRAST) and color==DIM else color))

func _plate(r: Rect2, edge: Color = EDGE, hot: bool = false) -> void:
    # Tinted glass and clipped corners. The hit rectangle stays square
    # even at the smallest user scale.
    var a:=r.position
    var b:=r.end
    var k:=minf(12.,minf(r.size.y*.18,r.size.x*.13))
    var shear:=k*.57
    var v:=PackedVector2Array([a+Vector2(k+shear,0),Vector2(b.x-4,a.y),
        Vector2(b.x,a.y+4),b-Vector2(shear,k),b-Vector2(k+shear,0),
        Vector2(a.x+4,b.y),Vector2(a.x,b.y-4),a+Vector2(shear,k)])
    var top:=Color("152436cc")
    var bot:=Color("040a12ca")
    var low:=Color("111b28ac")
    if hot:
        top=Color(Color("152538").lerp(edge,.22),.93)
        bot=Color("050910dc")
        low=Color(Color("131c29").lerp(edge,.15),.88)
    if _on(CONTRAST):
        top=Color("162333") if hot else Color("060b11")
        bot=Color.BLACK
        low=bot
        edge=Color(edge.lightened(.38),1.)
    top=_ink(top)
    low=_ink(low)
    bot=_ink(bot)
    edge=_ink(edge)
    draw_polygon(v,PackedColorArray([top,top,top,low,low,bot,bot,top]))
    v.append(v[0])
    draw_polyline(v,edge,1.45 if hot else 1.05,true)
    var glint:=_ink(Color("ecf5ff9b"))
    draw_line(v[0]+Vector2(2.,0.),v[0].lerp(v[1],.31),glint,1.2,true)
    draw_line(v[4],v[3],_ink(Color("cbe4ffb2")) if not hot else edge,1.4,true)
    if hot:
        var c:=Vector2(r.get_center().x,b.y-1.6)
        var span:=Vector2(minf(r.size.x*.28,42.),0)
        draw_line(c-span,c+span,edge,2.1,true)

func _draw() -> void:
    _paint_flight()
    if game and game.get("sortie") and game.sortie.live and not game.paused and game.phase in ["flight","runway"] and not game.hidden_ui:
        if game.sortie.live.rescue:game.sortie.live.rescue.paint(self)
        game.sortie.live.checklist.paint(self)

func _paint_flight() -> void:
    if game and game.phase=="end" and game.get("air_effects") and game._victory_time>0.:
        game.air_effects.layout(self)
        return
    if game == null or game.paused or game.phase not in ["taxi","runway","flight"]: return
    var a := _area.position
    var mid := _area.get_center().x
    _sync_options()
    _daylight=game.get("weather")!=3
    _key("pause")
    if game.get("sortie") and game.sortie.live and game.sortie.live.crew.step<3:
        game.sortie.live.crew.paint(self)
        return
    if game.phase == "taxi":
        _icon("taxi",a+Vector2(32,29),30,GOLD)
        _text("АВТ. РУЛЕНИЕ",a+Vector2(142,29),21)
        _skip()
        if _taxi_option():
            var zone:=_taxi_rect()
            _corners(zone.get_center(),zone.size.x-8.,zone.size.y-8.,10.)
            _icon("taxi",zone.position+Vector2(32,32),29,GOLD)
            _text("РУЛИТЬ САМОМУ",zone.get_center()+Vector2(18,0),20)
        return
    _instruments(mid)
    _fade=_button_alpha if _on(FADE) else 1.
    _key("camera")
    _joystick()
    _throttle()
    _mechanisms()
    if game.get("escort"):
        var hit:Rect2=_buttons.pulse
        var hold:bool=game.escort.following
        _corners(hit.get_center(),hit.size.x-8.,hit.size.y-8.,10.,GOLD if hold else WHITE)
        var at:=hit.get_center()
        var ink:Color=Color("93eacc") if hold else WHITE
        for offset in [Vector2(0,-20),Vector2(-16,-11),Vector2(16,-11)]:
            var u:Vector2=at+offset
            _stroke(u+Vector2(-7,6),u,ink,2.)
            _stroke(u,u+Vector2(7,6),ink,2.)
        _caption("СТРОЙ ВКЛ" if hold else "В СТРОЙ",at+Vector2(0,17),14.7,ink,hit.size.x-4.)
    elif _buttons.has("pulse") and not _driving():_pulse_key()
    if not game.free_flight and not _driving():
        _game_tokens()
        _ability("flare",["ЛТЦ","ДИПОЛИ","ЛОВУШКИ"][game.sortie.active.counter] if game.get("sortie") and game.sortie.live else "ЛОВУШКИ",game.flare_cd)
    elif game.get("range_mode")==true and not _driving():
        if _monitor_rect.has_area():
            var r:Rect2=_buttons.flare
            var enabled:bool=game.get("side_camera")==true
            var save:=_fade
            _fade*=_alpha("flare")
            _glyph(INSET,r.get_center(),minf(24.*_unit,r.size.y*.61),WHITE if enabled else Color(DIM,.7))
            _fade=save
        var ready:bool=game.arena!=null and game.arena.ready_to_drop
        _action_pad("tag",BOMB,"СБРОС",GOLD if ready else WHITE,"drop" in _held.values())
    _fade=1.
    _extras()
    if game.get("air_effects") and not _watching():
        game.air_effects.layout(self)
        contacts.avoid=game.air_effects.notice_rect
    if not _watching():
        _marker()
        _fire_sight()
    if game.get("rivals"):game.rivals.indicator(self)
    if _plot_rect.has_area():plot.paint(self,_plot_rect)
    if _mini_rect.has_area() and game.minimap:game.minimap.paint(self,_mini_rect)
    if _telemetry.has_area() and game.dynamics:
        var info:String=game.dynamics.info()
        if "М " in info:
            if game.dynamics.fuel>=.995 and game.dynamics.wind.length()<.5:info=""
            else:info="БАК  %d%%   ВЕТЕР  %d м/с"%[ceili(game.dynamics.fuel*100),roundi(game.dynamics.wind.length())]
        elif _rotor_display():
            if game.dynamics.fuel<=0.:info="Бак пуст  ·  Снижение"
            elif info=="Для заправки убери тягу":info="Для заправки убери шаг"
        if info!="":_caption(info,_telemetry.get_center(),13.8,GOLD if game.dynamics.fuel<=.2 else DIM,_telemetry.size.x)
    if _diagnostics.has_area():_graph()
    if _buttons.has("status"):_airframe()
    var hint:=_display_hint(game.hint.strip_edges())
    var y:=_reserved[1].get_center().y
    if game.get("up")!=null and game.up.has("aero") and game.up.aero.training:
        if game.condition.expanded<=0.:game.up.aero.instructor.draw(game.up.aero,self)
        if hint!="" and _width(hint,20)<_reserved[1].size.x-52.:_message(hint,mid,y,GOLD)
        return
    if game.get("turnaround") and game.turnaround.active:
        game.turnaround.paint(self,y)
    elif not game.free_flight and game.warning>0. and _inbound():
        _message("ВНИМАНИЕ   /   %.1f с"%game.warning,mid,y,HOT)
    elif not hint.is_empty():_message(hint,mid,y,GOLD)

func _fire_sight():
    var gun=game.get("pulses")
    if not gun or game.phase!="flight" or game.get("escort") or not gun.has_method("direction"):return
    if not (_fire_held or gun.held or gun.hit_flash>.0):return
    if game.get("sortie") and game.sortie.live and game.sortie.live.eyes.strict:return
    var distance:=560.
    if motion_dot.active and is_instance_valid(motion_dot.plane):
        distance=clampf(game.player.position.distance_to(motion_dot.plane.position),65.,1357.)
    var focus:Vector3=gun._socket()+gun.direction()*distance
    if game.camera.is_position_behind(focus):return
    var at:Vector2=game.camera.unproject_position(focus)*size/Vector2(game.surface.size)
    if not _area.grow(-20.*_unit).has_point(at):return
    var tone:=HOT if gun.stock.locked or gun.stock.remaining<=0 else GOLD
    var u:=_unit
    draw_circle(at,10.5*u,SHADE,false,3.4*u,true)
    draw_circle(at,10.5*u,tone,false,1.55*u,true)
    draw_circle(at,1.85*u,WHITE)
    var mark:float=clampf(gun.hit_flash/.15,0.,1.)
    for j in 4:
        var d:=Vector2.RIGHT.rotated(PI*.5*j)*u
        _stroke(at+d*11.,at+d*16.,tone,1.45*u)
        if mark>.0:
            var other:=d.rotated(PI*.25)
            _stroke(at+other*13.,at+other*(15.+8.*mark),Color(WHITE,mark),2.*u)

func _pulse_key(preview:=false):
    var stock=null if preview or not game.get("pulses") else game.pulses.stock
    var heat:float=stock.heat if stock else 0.
    var locked:bool=stock!=null and stock.locked
    var held:bool=stock!=null and game.pulses.held
    var empty:bool=stock!=null and stock.remaining==0
    var warn:=heat>=80. or locked
    var title:="ПУСТО" if empty else "ПЕРЕГРЕВ" if locked else "ЖАР  %d%%"%int(heat) if warn else "ОГОНЬ"
    _action_pad("pulse",SIGHT,title,HOT if warn else DIM if empty else WHITE,held or _fire_held)
    if stock and (_fire_held or heat>15.):
        var box:Rect2=_buttons.pulse
        var gain:=minf(box.size.x/88.,box.size.y/98.)
        var origin:=box.get_center()-Vector2(0,14.*gain)
        var k:=clampf(heat/100.,0.,1.)
        draw_arc(origin,24.*gain,-PI*.5,-PI*.5+TAU*k,22,_ink(GOLD.lerp(HOT,k)),2.25*gain,true)
        var pos:Vector2=origin+game.pulses.trim*21.*gain
        if _fire_held:draw_circle(pos,3.8*gain,GOLD)
    if stock and game.pulses.hit_flash>0.:
        var r:Rect2=_buttons.pulse
        var hot:=Color(GOLD,clampf(game.pulses.hit_flash*6.,0.,1.))
        draw_circle(r.get_center()-Vector2(0,r.size.y/7.),4.*_unit,_ink(hot),true,-1.,true)

func _graph():
    var b:=_diagnostics
    var g=game.performance
    _plate(b)
    var center:=b.get_center()
    _text("%d FPS   /   %.1f мс   /   %d%%"%[roundi(g.mean),1000./maxf(1.,g.mean),roundi(g.scale*100.)],center-Vector2(0,17),14)
    var n:int=g.history.size()
    for j in n:
        var left:float=b.position.x+9+j*(b.size.x-18)/maxi(1,n)
        var a:=Vector2(left,b.end.y-7.)
        var ratio:=clampf(g.history[j].x/g.limit,0.,1.)
        draw_line(a,a-Vector2(0,ratio*27),Color("8dddc3") if ratio>.85 else GOLD,2.)
    if g.reason!="" and g.level>0:_text(g.reason,center+Vector2(0,13),14)

func _skip():
    var r: Rect2 = _buttons.skip
    _corners(r.get_center(),r.size.x-8.,r.size.y-8.,10.,GOLD)
    var z:=r.size.x/214.
    _text("ПРОПУСТИТЬ",r.get_center()-Vector2(16.*z,0.),roundi(21.*z))
    _icon("skip",r.get_center()+Vector2(78.*z,0.),roundi(29.*z),GOLD)

func _mechanisms(preview:=false):
    var save:=_fade
    var aero:Rect2=_buttons.acro
    _fade=save*_alpha("acro")
    if _rotor_display():RotorUI.hover_button(self,aero,preview)
    elif not preview and _taxi_option():
        _glyph(WHEEL,aero.get_center(),aero.size.y*.55,GOLD if _driving() else WHITE)
    else:
        var active:bool=not preview and game.player.acro
        _glyph(LOOP,aero.get_center(),aero.size.y*.55,GOLD if active else WHITE)
    _fade=save
    if preview:_caption("КАРТА",_buttons.chart.get_center(),15.)
    if not preview and (looking or Input.is_key_pressed(KEY_V)):
        _fade=1.
        _caption("ОБЗОР   %03d°"%roundi(fposmod(-rad_to_deg(game.looking.x),360.)),_reserved[4].get_center(),16.,GOLD)
        _fade=save
    if _rotor_display():
        RotorUI.presets(self,preview)
        RotorUI.mode_button(self,preview)
        return
    if not preview and not _driving() and game.kind==2 and game.vehicle_id() not in [15,16]:return
    _divider(_buttons.gear,_buttons.flap,-11.,10.)
    for key in ["gear","flap"]:
        _fade=save*_alpha(key)
        var r:Rect2=_buttons[key]
        var gear:bool=key=="gear"
        var c:=r.get_center()
        var u:=r.size.y/81.
        var icon:=c-Vector2(0,15.*u)
        var label:=c+Vector2(0,18.*u)
        if not preview and _driving():
            var chosen:bool=game.ground_drive.reverse==gear and game.throttle>.01
            _glyph(TURN,icon,38.*u,GOLD if chosen else WHITE,not gear)
            _caption("НАЗАД" if gear else "ВПЕРЁД",label,14.7,GOLD if chosen else WHITE,r.size.x)
            continue
        var t:float=float(gear) if preview else (game.player.gear if gear else game.player.flap)
        var moving:=t>.001 and t<.999
        var tone:=GOLD if moving or key in _held.values() else WHITE
        if gear:
            _glyph(STRUT,icon,39.*u,Color(tone,1. if t>.03 else .65))
            if t<.999:
                var edge:=Vector2(12.,-12.)*u
                _line(icon-edge,icon+edge,tone,1.8)
            _caption("ШАССИ",label,14.7,tone,r.size.x)
        else:
            var id:int=game.vehicle_id() if game.has_method("vehicle_id") else game.kind
            var degrees:=24. if Fleet.flanker(id) else 32. if id==0 else 30. if id==1 else 21.83
            _glyph(FOIL,icon-Vector2(7.*u,0),67.*u,tone)
            var hinge:=icon+Vector2(20.*u,0)
            var fin:=Vector2.from_angle(.66+t*.56)*18.*u
            _line(hinge,hinge+fin,GOLD,3.8)
            draw_circle(hinge,3.1*u,_ink(SHADE),true,-1.,true)
            draw_circle(hinge,2.4*u,_ink(tone),false,1.3*u,true)
            if not preview and game.get("sortie") and game.sortie.live:
                var sys=game.sortie.live.health
                if sys.degrees(0)!=sys.degrees(1):
                    _caption("Л %d°    П %d°"%[sys.degrees(0),sys.degrees(1)],label,15.,HOT,r.size.x-3.)
                    continue
            _caption("ЗАКРЫЛКИ  %d°"%roundi(degrees*t),label,14.7,tone,r.size.x-3.)
    _fade=save

func _airframe(preview:=false):
    var r:Rect2=_buttons.status
    var save:=_fade
    _fade*=_alpha("status")
    if _rotor_display():RotorUI.status(self,r,preview)
    elif not preview and (game.condition.expanded>0. or game.condition.integrity.min()<99.):
        game.condition.paint(self,r,game.player.gear,game.get("sortie")!=null and game.sortie.live!=null)
    else:
        var c:=r.get_center()
        var w:=r.size.x*.84
        if preview or game.player.gear>.02:_line(c+Vector2(0,.27*w),c+Vector2(0,.5*w),GOLD,2.5)
        _glyph(JET,c,w)
    _fade=save

func _system_keys(key:String,title:String,active:bool):
    if not system_tray.has_area():return
    var center:=system_tray.get_center()
    var offset:=Vector2(system_tray.size.x*.25,0)
    var save:=_fade
    _fade=_button_alpha if _on(FADE) else 1.
    _glyph(PANEL,center-offset,24.*_unit,GOLD if "systems" in _held.values() else DIM)
    var at:=center+offset
    var glyph:=-1
    match key:
        "optic":glyph=MOON if title=="НОЧЬ" else EYE
        "radar":glyph=SCAN
        "hook":glyph=HOOK
        "chute":glyph=CHUTE
        "extinguish":glyph=FIRE
    var tone:=HOT if key=="extinguish" else GOLD if active else DIM
    if glyph>=0:_glyph(glyph,at,25.*_unit,tone)
    else:_caption(title,at,13.,tone,offset.x*1.95)
    _fade=save

# A mask atlas keeps all common strokes in a single texture. The underprint
# follows the glyph (never a filled button) against snow and bright clouds.
const KEYS=preload("res://flight/instruments/controls.svg")
enum { BOMB,GUN,SIGHT,STRUT,FOIL,PARK,TURN,JET,PHOTO,PAUSE,PANEL,MOON,
        WHEEL,LOOP,INSET,SCAN,EYE,SWAP,ROCKET,DECOY,CHUTE,HOOK,FIRE,HOVER }
const SHADE:=Color("06101dd1")
var _flight_font:=FontVariation.new()
var _strong:=FontVariation.new()

func _glyph(index:int,center:Vector2,width:float,tone:=WHITE,mirror:=false):
    var cell:=Vector2(index%6,floori(index/6.))*128.
    var dest:=Rect2(center-Vector2.ONE*width*.5,Vector2.ONE*width)
    var source:=Rect2(cell,Vector2(128,128))
    if mirror:dest.size.x*=-1.
    var dark:=Rect2(dest.position+Vector2(0,1.3),dest.size)
    draw_texture_rect_region(KEYS,dark,source,_ink(Color(SHADE,tone.a*.85)))
    draw_texture_rect_region(KEYS,dest,source,_ink(tone))

func _font_px(px:float)->int:
    var zoom:=float(_option6("text",100))*.01 if px<21. else 1.
    return maxi(11,roundi(px*_unit*zoom))

func _caption(value:String,center:Vector2,px:float,tone:=WHITE,span:=0.,strong:=false):
    var font:=_strong if strong else _flight_font
    var pt:=_font_px(px)
    var w:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
    if span>0. and w>span:
        pt=maxi(10,floori(pt*span/w))
        w=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
    var pos:=(center+Vector2(-w,font.get_ascent(pt)-font.get_descent(pt))*.5).round()
    var shade:=Color(SHADE,tone.a*(.98 if _on(CONTRAST) else .82 if _daylight else .65))
    draw_string_outline(font,pos,value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,5 if _on(CONTRAST) else 3 if _daylight else 2,_ink(shade))
    draw_string(font,pos,value,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,_ink(WHITE if tone==DIM and _on(CONTRAST) else tone))

func _line(a:Vector2,b:Vector2,c:=WHITE,width:=1.25):
    draw_line(a,b,_ink(Color(SHADE,c.a*(.92 if _on(CONTRAST) else .7 if _daylight else .45))),width*_unit+1.6,true)
    draw_line(a,b,_ink(c),width*_unit,true)

func _corners(c:Vector2,w:float,h:float,leg:float,tone:=WHITE):
    for x in [-1.,1.]:
        for y in [-1.,1.]:
            var a:Vector2=c+Vector2(x*w,y*h)*.5
            _line(a,a-Vector2(x*leg,0),tone,1.45)
            _line(a,a-Vector2(0,y*leg),tone,1.45)

func _divider(first:Rect2,second:Rect2,dy:float,span:float)->void:
    var gap:=second.position.x-first.end.x
    if gap<2. or gap>20.*_unit or absf(first.get_center().y-second.get_center().y)>4.:return
    var c:=Vector2(first.end.x+gap*.5,second.get_center().y+dy*_unit)
    _line(c-Vector2(0,span*_unit),c+Vector2(0,span*_unit),Color(WHITE,.77),1.)

func _action_pad(key:String,symbol:int,title:String,tone:=WHITE,pressed:=false,counter:=""):
    var r:Rect2=_buttons[key]
    var save:=_fade
    _fade*=_alpha(key)
    var u:=minf(r.size.x/88.,r.size.y/98.)
    var c:=r.get_center()-Vector2(0,14.*u)
    var ink:=GOLD if pressed and tone==WHITE else tone
    _corners(c,56.*u,49.*u,9.*u,ink)
    if pressed:draw_circle(c,23.*u,_ink(Color(ink,.11)),true,-1.,true)
    if counter!="":_caption(counter,c,18,ink,r.size.x*.72)
    elif symbol>=0:_glyph(symbol,c,(48. if symbol==BOMB or symbol==ROCKET else 36.)*u,ink)
    _caption(title,c+Vector2(0,44.*u),14.6,ink,r.size.x-3.)
    _fade=save

func _key(key:String):
    var save:=_fade
    _fade*=_alpha(key)
    var r:Rect2=_buttons[key]
    _glyph(PAUSE if key=="pause" else PHOTO,r.get_center(),r.size.y*.56,GOLD if key in _held.values() else WHITE)
    if key=="camera":_divider(r,_buttons.pause,0.,14.)
    _fade=save

func _message(s:String,x:float,y:float,color:Color):
    var centered:=s=="Увеличь тягу до 100%"
    var tone:=WHITE if centered else color
    var c:=Vector2(x,y)
    var px:=16.5
    var limit:=_reserved[1].size.x-50.*_unit
    var plain:=s.to_upper()
    if centered:plain="ТЯГА  100%  ДЛЯ ВЗЛЁТА"
    var w:=minf(limit,_flight_font.get_string_size(plain,HORIZONTAL_ALIGNMENT_LEFT,-1,_font_px(px)).x)
    if centered:
        var lead:="ТЯГА  "
        var one:="100%"
        var tail:="  ДЛЯ ВЗЛЁТА"
        var before:=_flight_font.get_string_size(lead,HORIZONTAL_ALIGNMENT_LEFT,-1,_font_px(px)).x
        var after:=_flight_font.get_string_size(tail,HORIZONTAL_ALIGNMENT_LEFT,-1,_font_px(px)).x
        _caption(lead,c+Vector2((before-w)*.5,0),px,WHITE)
        _caption(one,c+Vector2((before-after)*.5,0),px,GOLD,0.,true)
        _caption(tail,c+Vector2((w-after)*.5,0),px,WHITE)
    else:_caption(plain,c,px,tone,limit)
    for sign_x in [-1.,1.]:
        var at:Vector2=c+Vector2(sign_x*(w*.5+14.*_unit),0)
        _line(at,at+Vector2(sign_x*25.*_unit,0),Color(tone,.72),.95)

func _instruments(mid:float):
    var p=game.player
    var speed:=roundi(p.instrument_speed()*3.6)
    var id:int=game.vehicle_id() if game.has_method("vehicle_id") else game.kind
    var elevation:=maxi(0,roundi(p.position.y))
    var agl:=maxi(0,roundi(game.altitude))
    _scale_arc(_speed_center,false,float(speed)/Fleet.TOP_KMH[id])
    _scale_arc(_height_center,true,sqrt(elevation/12000.))
    _value(_speed_center,str(speed),"КМ/Ч")
    _value(_height_center,str(elevation),"М")
    var ambient:float=game.dynamics.sound_speed if game.get("dynamics") else 335.
    var mach:float=p.instrument_speed()/maxf(ambient,1.)
    var row:=0
    if not _rotor_display():
        _detail(_speed_center,row,"М  %.2f"%mach)
        row+=1
    if _on(LOAD):
        _detail(_speed_center,row,"G  %.1f"%_load,HOT if absf(_load)>5. else WHITE)
        row+=1
    if _on(INCIDENCE) and not _rotor_display():
        _detail(_speed_center,row,"УА  %d°"%roundi(_incidence(p)),HOT if p.stalled else WHITE)
    if _rotor_display():
        RotorUI.drift(self,_speed_center+Vector2(0,90.*_unit),108.*_unit)
    _detail(_height_center,0,"РВ  %d"%agl)
    if _on(VARIO) or _rotor_display():
        var rate:float=0. if absf(p.velocity.y)<.05 else p.velocity.y
        _detail(_height_center,1,"ВС  %.1f"%rate,HOT if rate< -8. and agl<100 else WHITE)
    if _on(CLOCK):_detail(_height_center,2,_elapsed(game.clock))
    _compass(mid)
    _stores()
    _navigation()
    if not game.free_flight:
        var at:=objective_corner()+Vector2(96,30)
        _caption("%d  /  %d"%[game.score,game.sortie.current.get("goal",5) if game.get("sortie") else 5],at-Vector2(22,0),16.,WHITE)
        for i in 3:
            var base:=at+Vector2(30+i*12,7)
            var filled:=1. if i<game.lives else 0.
            if i==game.lives-1 and game.get("rivals"):
                filled-=float(game.rivals.lost_pips)/game.Rules.PIPS
            var stroke:=Vector2(4,-14)
            _line(base,base+stroke,EDGE,4.)
            if filled>0.:_line(base,base+stroke*filled,GOLD if filled>=1. else HOT,4.)

func objective_corner()->Vector2:
    return Vector2(_ammo_rect.position.x-196.,_ammo_rect.position.y)

func _scale_arc(c:Vector2,right:bool,ratio:float):
    var sign_x:float=-1. if right else 1.
    var pivot:=c+Vector2(75.*sign_x,18.)*_unit
    var a:float=-.795 if right else PI-.155
    var radius:=122.*_unit
    draw_arc(pivot,radius,a,a+.95,32,Color(SHADE,.44),3.*_unit,true)
    draw_arc(pivot,radius,a,a+.95,32,WHITE,1.08*_unit,true)
    for i in 17:
        var ang:float=-.155+.95*i/16.
        var axis:=Vector2(-cos(ang)*sign_x,-sin(ang))
        var major:=i%4==0
        _line(pivot+axis*radius,pivot+axis*(radius+(10. if major else 5.)*_unit),Color(WHITE,1. if major else .81),.99)
    var angle:=.325+clampf(ratio,0.,1.)*.44
    var arm:=Vector2(-cos(angle)*sign_x,-sin(angle))
    _line(pivot+arm*(radius-18.*_unit),pivot+arm*(radius-1.*_unit),GOLD,2.9)

func _value(c:Vector2,text:String,units:String):
    _caption(text,c,31.,WHITE,82.*_unit)
    _caption(units,c+Vector2(0,26.)*_unit,13.4)
    _line(c+Vector2(-22,46.)*_unit,c+Vector2(18,46.)*_unit,Color(WHITE,.8),.9)

func _detail(c:Vector2,line:int,text:String,tone:=WHITE):
    var px:=_font_px(14.8)
    var w:=minf(92.*_unit,_flight_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)
    _caption(text,c+Vector2(-24.*_unit+w*.5,(66.+line*21.)*_unit),14.8,tone,92.*_unit)

func _compass(mid:float):
    var u:=_unit
    var top:=_area.position.y+18.*u
    var course:=fposmod(rad_to_deg(game.player.heading),360.)
    var first:=floori(course/2.5)
    for i in range(first-13,first+15):
        var delta:=i*2.5-course
        var mag:=absf(delta)
        if mag>32. or mag<1.6:continue
        var major:=i%4==0
        var x:=mid+delta*6.45*u
        var color:=Color(WHITE,1.-smoothstep(30.,32.,mag))
        _line(Vector2(x,top+(13. if major else 16.)*u),Vector2(x,top+21.*u),color,1.2 if major else 1.)
        if major and mag>4.8:_caption("%03d"%posmod(roundi(i*2.5),360),Vector2(x,top),15.3,Color(WHITE,color.a*smoothstep(4.8,6.6,mag)),42.*u)
    _caption("%03d"%posmod(roundi(course),360),Vector2(mid,top),16.7,GOLD,45.*u,true)
    var foot:=Vector2(mid,top+21.*u)
    for direction in [-1.,1.]:_line(foot,foot+Vector2(direction*6.*u,-7.*u),GOLD,2.6)

func _inbound()->bool:
    return not game.get("sortie") or not game.sortie.live or game.sortie.live._warned

func _stores():
    var u:=_unit
    var g=game
    var arena=g.get("arena")
    var mixed=g.get("sector")
    if mixed and mixed.ground_mode and mixed.capacity:arena=mixed
    var rack=g.craft.get("wing") if g.get("craft") else null
    var label:=""
    var count:=0
    if arena:
        label=arena.Plan.FAB[arena.fab]
        count=arena.stock
    elif not g.free_flight and _rotor_display() and g.get("comet_view"):
        label=g.sortie.live.guidance_name() if g.get("sortie") and g.sortie.live else "РАКЕТЫ"
        count=g.comet_view.remaining
    elif not g.free_flight and rack:
        label=g.sortie.live.guidance_name() if g.get("sortie") and g.sortie.live else "ИК"
        count=rack.count
    var origin:=_ammo_rect.position+Vector2(36.,9.)*u
    if label!="":
        _store_line(origin,BOMB if arena else ROCKET,label,"×%d"%count,GOLD if count else HOT)
        origin.y+=25.*u
    if g.get("comet_view") and g.get("focus_ring") and g.get("sparks"):
        var caption:=""
        var clip=g.sparks.clip
        if g.tag_target>=0:caption=g.focus_ring.channel()
        elif clip.active and clip.round_id==2101:caption="ВЕДИ ПАЛЬЦЕМ"
        elif clip.active and clip.round_id==2201:caption="В ЛУЧЕ" if clip.in_beam else "ЛУЧ ПОТЕРЯН"
        elif g.focus_ring.ready and _watching():caption="ЗАХВАЧЕН"
        if mixed and caption=="":
            caption="ЗЕМЛЯ   /   "+str(mixed.cleared)+" ИЗ 4    ›" if mixed.ground_mode else "ВОЗДУХ   /   ЗЕМЛЯ   ›"
        if caption!="":
            _caption(caption,_ammo_rect.position+Vector2(94.,69.)*u,13.4,HOT if clip.coasting else GOLD,172.*u,true)
    if not g.get("pulses") or g.get("escort"):return
    var stock=g.pulses.stock
    var heat:float=stock.heat
    var warning:bool=heat>=80. or stock.locked
    _store_line(origin,GUN,"ПУШКА",str(stock.remaining),HOT if warning or not stock.remaining else WHITE)
    if heat>.01:
        var a:=origin+Vector2(37.,13.)*u
        var span:=Vector2(99.*u,0.)
        _line(a,a+span,Color(WHITE,.45),2.)
        _line(a,a+span*heat*.01,HOT if warning else WHITE.lerp(GOLD,heat/72.),2.7)
        if stock.locked:_line(a+span*.4-Vector2(0,4),a+span*.4+Vector2(0,4),WHITE)

func _store_line(c:Vector2,icon:int,title:String,count:String,tone:Color):
    var u:=_unit
    _glyph(icon,c,45.*u)
    var w:=minf(68.*u,_flight_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,_font_px(14.7)).x)
    _caption(title,c+Vector2(37.*u+w*.5,0),14.7,WHITE,68.*u)
    _caption(count,c+Vector2(123.*u,0),15.4,tone,41.*u,icon!=GUN)

func _navigation():
    var g=game
    var p=g.player
    var field=g.get("arena")
    var mixed=g.get("sector")
    if mixed and mixed.ground_mode:field=mixed
    var chart:Rect2=_buttons.chart
    var target:=""
    var home:bool=_on(RUNWAY) and not g.get("trial") and not g.get("escort")
    if field:
        if field.nearest>=0:
            var pos:Vector3=field.HOME if field.homeward else field.centers[field.nearest]
            var d:float=p.position.distance_to(pos)
            target=("ДОМ" if field.homeward else field.TITLES[field.nearest])+"   "+("%.0f км"%(d/1000.) if d>=10000. else _format_distance(d))
            if field.servicing>0.:target="СНАРЯЖЕНИЕ   %d с"%ceili(field._service_time-field.servicing)
        else:target="ВЫПОЛНЕНО"
    elif g.get("nav") and g.nav.active(g):
        var delta:Vector2=g.nav_points[g.nav.cursor]-g.nav.location(g)
        target="№%d   %s"%[g.nav.cursor+1,_format_distance(delta.length())]
    else:target="КАРТА"
    var saved:=_fade
    _fade*=_alpha("chart")
    var first:=chart.get_center()-Vector2(0,chart.size.y*.29 if home else 0.)
    _row(chart,first.y,target)
    if home:
        _row(chart,first.y+chart.size.y*.42,"ВПП    "+_format_distance(Vector2(p.position.x,p.position.z).length()))
    _fade=saved
    if field and not mixed and (p.airborne or field.cleared>0 or field.servicing>0.):
        var at:=objective_corner()+Vector2(96,24)
        _caption("БАЗЫ    %d / %d"%[field.cleared,field.TOTAL],at,14.,WHITE)
        if field.nearest>=0 and not field.homeward:
            for n in 4:
                var base:=at+Vector2(24.*n-46.,16.)
                _line(base,base+Vector2(20,0),GOLD if field.hp[field.nearest]>n else EDGE,2.3)

func _row(r:Rect2,y:float,s:String):
    var w:=minf(r.size.x-4.,_flight_font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,_font_px(14.9)).x)
    var x:=minf(r.get_center().x-r.size.x*.32,r.end.x-w-2.)
    _caption(s,Vector2(x+w*.5,y),14.9,WHITE,r.size.x-4.)

func _joystick()->void:
    var save:=_fade
    for side in ["left","right"]:
        _fade=save*_alpha(side)
        var r:Rect2=_buttons[side]
        var active:=rudder<-.04 if side=="left" else rudder>.04
        var tint:=GOLD if active else WHITE
        var c:=r.get_center()
        var u:=r.size.x/60.
        _corners(c,52.*u,45.*u,9.*u,tint)
        _glyph(TURN,c-Vector2(0,3.*u),38.*u,tint,side=="right")
    _fade=save*_alpha("stick")
    var z:float=_buttons.stick.size.x/146.
    var origin:=_neutral if _pad_finger and _option6("float") else _pad
    var active_pad:bool="stick" in _held.values()
    var shade:=GOLD if active_pad else WHITE
    _corners(origin,102.*z,91.*z,13.*z,shade)
    var at:=origin+stick*_throw_radius()
    if active_pad and stick.length()>.08:
        _line(origin,at,Color(GOLD,.68),1.6)
        draw_circle(origin,3.,_ink(WHITE),false,1.3,true)
    for axis in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
        _line(at+axis*10.*z,at+axis*20.*z,shade,1.)
    draw_circle(at,4.2*z,_ink(SHADE),true,-1.,true)
    draw_circle(at,3.8*z,_ink(shade),true,-1.,true)
    _fade=save

func _throttle(value:float=-1.)->void:
    var save:=_fade
    _fade*=_alpha("throttle")
    if value<0.:value=game.throttle
    var r:Rect2=_buttons.throttle
    var u:=r.size.x/76.
    var x:=r.get_center().x
    var start:=Vector2(x,r.position.y+70.)
    var end:=Vector2(x,r.end.y-23.)
    var grip:=end.lerp(start,value)
    var taxi:=_driving()
    var rotor:=_rotor_display()
    var held:bool="throttle" in _held.values()
    var thrust:=GOLD
    if rotor and absf(value-.5)<=RotorUI.Rotor.DETENT:thrust=RotorUI.accent(self)
    _caption("КМ/Ч" if taxi else "ШАГ" if rotor else "ТЯГА",Vector2(x,r.position.y+15.),15.5,WHITE,r.size.x)
    _caption(str(roundi(25.*value)) if taxi else "%d%%"%roundi(value*100.),Vector2(x,r.position.y+41.),21,thrust,r.size.x,true)
    _line(start,end,WHITE,1.5)
    for i in 25:
        var tick:=end.lerp(start,i/24.)
        var major:=i%4==0
        for sign_x in [-1.,1.]:
            var axis:=Vector2(sign_x*u,0)
            var tone:=thrust if rotor and i==12 else Color(WHITE,.92 if major else .73)
            _line(tick+axis*(10. if major else 12.),tick+axis*(19. if major else 17.),tone,1.1 if major else .9)
    var half:=Vector2(16.*u,0)
    var ink:=thrust if held else WHITE
    draw_line(grip-half,grip+half,_ink(SHADE),13.*u,true)
    draw_line(grip-half,grip+half,_ink(ink),11.*u,true)
    for sign_x in [-1.,1.]:draw_circle(grip+half*sign_x,5.5*u,_ink(ink),true,-1.,true)
    _fade=save*_alpha("brake")
    var b:Rect2=_buttons.brake
    var c:=b.get_center()
    var z:=b.size.y/81.
    if not rotor and not taxi:_divider(_buttons.flap,b,-11.,10.)
    _glyph(PARK,c-Vector2(0,19.*z),33.*z,GOLD if brake else WHITE)
    _line(c-Vector2(17.*z,0.),c+Vector2(17.*z,0.),GOLD,3. if brake or value==0. else 1.)
    _caption("СТОП" if rotor or taxi else "ТОРМОЗ",c+Vector2(0,18.*z),14.7,GOLD if brake else WHITE,b.size.x-3.)
    _fade=save

func _watching()->bool:
    return game.get("comet_view")!=null and game.comet_view.live

func _multiple()->bool:
    var ring=game.get("focus_ring")
    return ring!=null and ring.count>1 and not _watching()

func _hand_flying()->bool:
    return game.get("sparks")!=null and game.sparks.clip.active and game.sparks.clip.round_id==2101

func _game_tokens(preview:=false):
    if _buttons.has("cycle") and (preview or _multiple()):
        _action_pad("cycle",SWAP,"ЦЕЛЬ",GOLD,"cycle" in _held.values())
    var view=game.get("comet_view")
    if _buttons.has("watch"):
        var on:bool=not preview and view!=null and view.letterbox()
        if not preview and game.get("sector") and game.sector.ground_mode and game.sector.capacity:on=game.side_camera
        _action_pad("watch",EYE,"НАЗАД" if on else "СЛЕДИТЬ",GOLD if on else WHITE,"watch" in _held.values())
    if not preview and game.get("sector") and game.sector.ground_mode and game.sector.capacity:
        var possible:bool=game.sector.ready_to_drop
        _action_pad("tag",BOMB,"СБРОС" if game.sector.stock else "ПУСТО",GOLD if possible else DIM,"tag" in _held.values())
    elif _rotor_display():
        var count:int=view.remaining if view and not preview else 60
        var holding:bool=count>0 and ("tag" in _held.values() or (view and view._keyboard))
        _action_pad("tag",ROCKET,"РАКЕТЫ" if count else "ПУСТО",WHITE if count else DIM,holding)
    elif not preview and _hand_flying():
        var mid:Vector2=_buttons.tag.get_center()-Vector2(0,13.*_unit)
        _action_pad("tag",SWAP,"ВЕСТИ",GOLD,"tag" in _held.values())
        if round_drag!=Vector2.ZERO:
            _line(mid,mid+round_drag*28.*_unit,GOLD,2.)
            draw_circle(mid+round_drag*28.*_unit,4.*_unit,GOLD)
    else:
        _ability("tag","ПУСК",0. if preview else game.tag_cd,preview)

func _ability(key:String,label:String,cooldown:float,preview:=false):
    var ready:=cooldown<=0.
    var col:=WHITE if ready else DIM
    if key=="tag" and not preview and game.get("focus_ring") and game.focus_ring.ready:col=GOLD
    if key=="flare" and not preview and game.warning>0. and _inbound() and ready:col=HOT
    _action_pad(key,ROCKET if key=="tag" else DECOY,label,col,key in _held.values(),"" if ready else "%.1f"%cooldown)

func _clear_label(box:Rect2) -> bool:
    if not _area.encloses(box):return false
    for key in _buttons:
        if key=="skip" or (game.kind==2 and game.vehicle_id() not in [15,16] and key in ["gear","flap"]) or (key=="cycle" and not _multiple()):continue
        if box.intersects(_buttons[key]):return false
    if box.intersects(_reserved[0]):return false
    for i in range(6,_reserved.size()):
        if i==9 and game.phase=="flight" and game.get("altitude")!=null and game.altitude>=65.:continue
        if box.intersects(_reserved[i]):return false
    if _instruments_rect.has_area() and box.intersects(_instruments_rect):return false
    if _alert_rect.has_area() and box.intersects(_alert_rect):return false

    if (_plot_rect.has_area() or game.player.acro) and box.intersects(_reserved[3]):return false
    if game.hint!="" or game.warning>0.:
        if box.intersects(_reserved[1]) or box.intersects(_reserved[2]):return false
    if box.intersects(_reserved[4]):return false
    return true

func _marker() -> void:
    if game.get("sortie") and game.sortie.live and game.sortie.live.eyes.strict:return
    contacts.cue_area=Rect2(motion_dot.point-Vector2.ONE*13.,Vector2.ONE*26.) if motion_dot.active else Rect2()
    if contacts.count>0:contacts.paint(self)
    if motion_dot.active and not contacts.avoid.intersects(contacts.cue_area):motion_dot.paint(self)

# Only the editor and HUD share the drawing API. The preview keeps the
# standard colours and does not subscribe to the aircraft's instruments.
func _sync_options() -> void:
    var values=game.get("instruments")
    _settings=values if values is Array else []

func _on(key:int) -> bool:
    return key<_settings.size() and _settings[key]==true

func _ink(c:Color) -> Color:
    return c if _fade==1. else Color(c,c.a*_fade)

func _display_hint(hint:String) -> String:
    if _terrain_alert and hint=="Низкая высота":return ""
    return hint

func _format_distance(meters:float, precise:=false) -> String:
    if meters<1000.:return "%d м"%roundi(meters)
    return ("%.2f км" if precise else "%.1f км")%(meters/1000.)

func _physics_process(dt:float) -> void:
    if not is_visible_in_tree() or not game or game.paused or game.phase not in ["flight","runway"]: return
    _sync_options()
    if not is_instance_valid(game.get("player")):return
    _update_gauges(game.player,dt)
    var ring=game.get("focus_ring")
    contacts.refresh(self,dt,ring.current if ring else null)
    motion_dot.update(self,dt)

func _on_strip(p:Vector3) -> bool:
    if game and is_instance_valid(game.get("player")) and game.player.has_method("strip_index"):return game.player.strip_index(p)>=0
    return absf(p.x)<=32.5 and absf(p.z)<=1530.

func _update_gauges(p:Node3D,dt:float) -> void:
    var v:Vector3=p.velocity
    if _on(LOAD) and _initialized and p.airborne and dt>0.:
        # Component of specific force along the aircraft's vertical axis.
        var normal:=((v-_previous_v)/(dt*9.81)+Vector3.UP).dot(p.basis.y)
        _load=lerpf(_load,normal,1.-exp(-dt*12.))
    else:_load=1.
    _initialized=true
    _previous_v=v
    if _on(FADE) and p.airborne and _held.is_empty() and game.warning<=0.:
        _idle+=dt
        _button_alpha=lerpf(1.,.40,smoothstep(2.,2.55,_idle))
    else:
        _idle=0.
        _button_alpha=1.
    var height:float=game.altitude
    var descending:=maxf(0.,-v.y)
    var floor_m:=clampf(35.+descending*1.7,35.,350.)
    var landing:bool=_on_strip(p.position) and p.gear>.97 and descending<8. and p.speed<1.85*p.takeoff_speed
    if _rotor_display():
        landing=descending<4. and p.speed<7. and not p.crashed
    # Reuse the game's terrain height function. Two samples at 8 Hz avoid
    # extra ray casts, even at 120 FPS. Also catch rising terrain in level flight.
    _terrain_refresh-=dt
    if not _on(TERRAIN) or not p.airborne or landing:
        _terrain_ahead=false
        _terrain_refresh=0.
        _terrain_alert=false
    else:
        if _terrain_refresh<=0.:
            _terrain_refresh=.125
            _terrain_ahead=false
            if game.has_method("_ground"):
                for seconds in [.85,1.7]:
                    var sample:Vector3=p.position+v*seconds
                    var ground:float=game._ground(sample)
                    if sample.y-ground<8. and (v.y<1. or ground>p.position.y+2.):
                        _terrain_ahead=true
                        break
        _terrain_alert=_terrain_ahead or (v.y<1. and height<floor_m+(10. if _terrain_alert else 0.))
    _alert_time=fmod(_alert_time+dt,1.) if _terrain_alert else 0.

func _incidence(p:Node3D) -> float:
    var local:Vector3=p.basis.transposed()*p.velocity
    if local.y*local.y+local.z*local.z<1.:return 0.
    var value:=rad_to_deg(atan2(-local.y,-local.z))
    return 0. if absf(value)<.05 else value

func _runway_bearing(p:Node3D) -> float:
    return wrapf(atan2(-p.position.x,p.position.z)-p.heading,-PI,PI)

func _elapsed(seconds:float) -> String:
    var mmss:="%02d:%02d"%[floori(seconds/60.)%60,floori(seconds)%60]
    return ("%d:"%floori(seconds/3600.))+mmss if seconds>=3600. else mmss

func _extras():
    _instruments_rect=Rect2()
    _alert_rect=Rect2()
    if not _watching() and (_on(HORIZON) or _on(VECTOR)):_flight_scope(game.player)
    if _terrain_alert and _on(TERRAIN):
        var c:=_reserved[2].get_center()
        _alert_rect=_box(c,246,39)
        _caption("РЕЛЬЕФ ВПЕРЕДИ" if _terrain_ahead else "МАЛАЯ ВЫСОТА",c,16.,HOT,_alert_rect.size.x,true)

func _flight_scope(p:Node3D):
    var center:=_sight()
    var u:=_unit
    if _on(HORIZON):
        var axis:=Vector2.RIGHT.rotated(-p.roll)
        var down:=Vector2.DOWN.rotated(-p.roll)
        var degrees:=rad_to_deg(p.pitch)
        var tick:=roundi(degrees/10.)
        for j in range(tick-1,tick+2):
            var angle:=10*j
            if absi(angle)>90:continue
            var delta:float=(degrees-angle)*6.7
            # The datum already marks zero on the ground. Keep the aircraft
            # clear below it; in the air show the negative pitch marks too.
            if absf(delta)>84. or (not p.airborne and angle<=0):continue
            var start:=center+down*delta*u
            var tint:=Color(WHITE,1.-smoothstep(70.,84.,absf(delta)))
            for side in [-1.,1.]:
                var step:=axis*u*float(side)
                if angle==0:
                    _line(start+step*38.,start+step*87.,tint,1.3)
                else:
                    for part in 4:
                        var cursor:=start+step*(31.+16.*part)
                        _line(cursor,cursor+step*8.,tint,1.1)
                _caption(str(angle),start+step*106.,14.7,tint)
        for side in [-1.,1.]:
            _line(center+Vector2(7.*side*u,0),center+Vector2(30.*side*u,0),WHITE,1.3)
        _line(center-Vector2(0,7.*u),center-Vector2(0,12.*u),WHITE,1.4)
        draw_circle(center,6.6*u,Color(SHADE,.56),false,3.*u,true)
        draw_circle(center,6.6*u,WHITE,false,1.35*u,true)
        if p.acro and p.airborne:_caption("%+d°"%roundi(degrees),center+Vector2(0,26.)*u,14.,GOLD)
    if _on(VECTOR) and p.airborne and p.velocity.length_squared()>4.:
        var offset:=_flight_offset(p)
        var c:=center+offset
        var accent:=GOLD if offset.length()>=24.95 else Color("8ef1ca")
        draw_circle(c,5.,accent,false,1.7,true)
        for d in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
            _line(c+d*5.,c+d*11.,accent,1.6)

func _stroke(a:Vector2,b:Vector2,c:Color,w:float=1.6):
    draw_line(a,b,Color(Color("071522cf"),c.a*.8),w+2.6,true)
    draw_line(a,b,c,w,true)

func _flight_offset(p:Node3D) -> Vector2:
    var local:Vector3=p.basis.transposed()*p.velocity.normalized()
    var dir:=Vector2(local.x,-local.y)
    if dir.length_squared()<.000001 and local.z>0.:return Vector2.DOWN*25.
    var travel:=atan2(dir.length(),-local.z)
    return dir.normalized()*minf(25.,rad_to_deg(travel)*1.6)
