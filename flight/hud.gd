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
const GOLD := Color("ffd093")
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
func _rotor_display()->bool:
    return game!=null and game.has_method("vehicle_id") and Fleet.rotor(game.vehicle_id())

func _option6(k:String,fallback=false):
    if game!=null and game.get("up")!=null and game.up.has("mobile"):
        return game.up.mobile.prefs.get(k,fallback)
    return fallback
var _area := Rect2()
var _defaults := {}
var _reserved: Array[Rect2] = []
const STICK_RADIUS := 112.
const PADDING := 5.


func _ready() -> void:
    if game and is_instance_valid(game.get("traffic")):contacts.setup(game.traffic)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
    _area = _area.grow(-22)
    var a := _area.position
    var b := _area.end
    _pad = Vector2(a.x+114,b.y-183)
    var middle:=_area.get_center().x
    _defaults = {
        "stick":Rect2(_pad-Vector2.ONE*STICK_RADIUS,Vector2.ONE*STICK_RADIUS*2.),
        "chart":Rect2(a.x,a.y+70,148,55),
        "acro":Rect2(a.x+158,a.y+70,168,55),
        "gear":Rect2(middle-180,b.y-65,168,65),
        "flap":Rect2(middle,b.y-65,180,65),
        "pause":Rect2(b.x-64,a.y,64,58),
        "camera":Rect2(b.x-140,a.y,64,58),
        "skip":Rect2(b.x-214,b.y-64,214,64),
        "left":Rect2(a.x+12,b.y-60,96,60),
        "right":Rect2(a.x+120,b.y-60,96,60),
        "brake":Rect2(b.x-98,b.y-60,98,60),
        "throttle":Rect2(b.x-92,b.y-382,86,302),
        "tag":Rect2(b.x-230,b.y-221,108,102),
        "flare":Rect2(b.x-262,b.y-100,140,94)
    }

    if _rotor_display():
        _defaults["manual"]=Rect2(a.x,a.y+136,193,52)
    if game and game.get("condition")!=null:
        if game.show_state or self.has_method("_tool"):
            _defaults["status"]=Rect2(a.x+240,b.y-150,106,144)
        _defaults["pulse"]=Rect2(b.x-260,b.y-313,138,76)
        if (game.get("comet_view")!=null or self.has_method("_tool")):
            _defaults["watch"]=Rect2(b.x-368,b.y-204,122,72)
            _defaults["cycle"]=Rect2(b.x-372,b.y-307,98,68)
        _look_gain=game.look_gain/100.
        _opacity=game.hud_opacity
    # Reserve the instruments, flight messages, pitch, free-look/award strip
    # and a central sightline. Editor tools fit inside the instrument strip.
    var band:=minf(596.,_area.size.x-676.)
    var inset:=Rect2(b.x-250.,a.y+70.,250.,55.)
    if (game and is_instance_valid(game.get("traffic"))) or has_method("_tool"):
        inset=Rect2(b.x-plot.FACE,a.y+68.,plot.FACE,plot.FACE)
    _reserved.assign([
        Rect2(a.x,a.y,_area.size.x-148.,60.),
        Rect2(middle-band*.5,a.y+66.,band,60.),
        Rect2(middle-minf(347.,_area.size.x*.29),a.y+132.,minf(694.,_area.size.x*.58),56.),
        inset,
        Rect2(middle-206.,b.y-139.,412.,61.),
        Rect2(size*.5-Vector2(146.,84.),Vector2(292.,168.))
    ])

func _normal(key:String,r:Rect2) -> Vector2:
    var range_xy:=(_area.size-Vector2(_defaults[key].size)).max(Vector2.ONE)
    return ((r.get_center()-_defaults[key].size*.5-_area.position)/range_xy).clamp(Vector2.ZERO,Vector2.ONE)

func _fit(r:Rect2) -> Rect2:
    r.position=r.position.round().clamp(_area.position,(_area.end-r.size).max(_area.position))
    return r

func _valid(key:String,r:Rect2) -> bool:
    var padded:=r.grow(PADDING)
    for block in _reserved:
        if block.intersects(padded): return false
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

func _apply_layout(layout:Dictionary) -> void:
    _buttons=_defaults.duplicate()
    var fit_later:Array=[]
    if game and game.get("hud_scales") is Dictionary:
        for key in _defaults:
            if key in ["manual","status","pulse","watch","cycle"] or game.hud_scales.get(key,100)!=100:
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
        var factor:=clampf(float(game.hud_scales.get(key,100))/100.,.80,1.25)
        var target:=Rect2()
        while factor>=.799:
            r.size=(seed.size*factor).round()
            r.position=anchor-r.size*.5
            target=_reflow(key,_fit(r))
            if target.has_area():break
            factor-=.05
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
    if game and game.get("condition")!=null and not self.has_method("_tool"):
        var top_right:=Vector2(_area.end.x-132,_area.position.y+134)
        if is_instance_valid(game.get("traffic")):
            _plot_rect=_reserved[3]
            top_right.x=_plot_rect.position.x-140.
        if game.map_scale>0 and not game.get("escort"):
            _mini_rect=_instrument(Rect2(top_right,Vector2(128,128)))
        if game.simulation!=0:_telemetry=_instrument(Rect2(_area.position+Vector2(0,136),Vector2(240,36)))
        if game.show_chart:_diagnostics=_instrument(Rect2(_area.position+Vector2(0,188),Vector2(210,66)))
        if game.get("range_mode")==true:
            for dims in [Vector2(282.,161.),Vector2(230.,132.),Vector2(182.,105.)]:
                _monitor_rect=_instrument(Rect2(_area.position+Vector2(0.,189.),dims))
                if _monitor_rect.has_area():break

    system_tray=Rect2()
    if game and game.get("sortie") and game.sortie.live and not game.get("_tool"):
        for span in [184.,158.,140.]:
            system_tray=_instrument(Rect2(_area.position+Vector2(0,182),Vector2(span,48)))
            if system_tray.has_area():break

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

func _joined_pedals()->bool:
    if not _option6("slide",true) or self.has_method("_tool"):return false
    var a:Rect2=_buttons.left
    var b:Rect2=_buttons.right
    # Custom layouts may put the two pedals far apart. Never cover other
    # controls or swallow view drags across the gap between them.
    if absf(a.get_center().y-b.get_center().y)>5. or absf(a.size.y-b.size.y)>6.:return false
    if b.position.x<a.end.x or b.position.x-a.end.x>32.:return false
    var both:=a.merge(b)
    for k in _buttons:
        if k not in ["left","right","skip"] and _buttons[k].intersects(both):return false
    return true

func _taxi_option()->bool:
    return game and game.get("ground_drive")!=null and (game.ground_drive.active or game.ground_drive.available(game))

func _driving()->bool:
    return game and game.get("ground_drive")!=null and game.ground_drive.active

func _taxi_rect()->Rect2:
    var at:=_area.position.x if _buttons.skip.get_center().x>_area.get_center().x else _area.end.x-250.
    return Rect2(at,_area.end.y-64,250,64)

func _hit(p: Vector2) -> String:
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
    return "orbit" if _area.has_point(p) else ""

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
    if name_key=="tag" and not down and not up and not _buttons.tag.grow(14.).has_point(p):
        _held.erase(id)
        return
    if name_key=="mini" and game.get("minimap")!=null and (down or up):
        if up:_held.erase(id)
        game.minimap.touch(game,down,(event is InputEventScreenTouch and event.canceled) or not _mini_rect.has_point(p))
        return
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
        var v:Vector2 = (p-(_neutral if _pad_finger else _pad))/(76.*_buttons.stick.size.x/(2.*STICK_RADIUS))
        stick = v.normalized()*clampf((v.length()-.08)/.92,0.,1.)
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
    elif down and name_key=="pulse":
        if game.get("escort"):game.action("station")
        elif game.get("pulses"):game.pulses.tap()
    elif down and name_key in ["systems","quick"]:
        game.action(name_key)
        return
    elif down and name_key in ["taxi_control","taxi_back","taxi_forward","cycle","side","manual","camera","pause","skip","tag","watch","flare","gear","flap","acro","chart","status","drop","mini"]:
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
    if game and game.phase=="end" and game.get("air_effects") and game._victory_time>0.:
        game.air_effects.layout(self)
        return
    if game == null or game.paused or game.phase not in ["taxi","runway","flight"]: return
    var a := _area.position
    var b := _area.end
    var mid := _area.get_center().x
    _sync_options()
    _key("pause")
    if game.phase == "taxi":
        _plate(Rect2(a,Vector2(244,58)),GOLD)
        _icon("taxi",a+Vector2(32,29),30,GOLD)
        _text("АВТ. РУЛЕНИЕ",a+Vector2(142,29),21)
        _skip()
        if _taxi_option():
            var zone:=_taxi_rect()
            _plate(zone)
            _icon("taxi",zone.position+Vector2(32,32),29,GOLD)
            _text("РУЛИТЬ САМОМУ",zone.get_center()+Vector2(18,0),20)
        return
    _instruments(a,b.x,mid)
    _fade=_button_alpha if _on(FADE) else 1.
    _key("camera")
    _joystick()
    _throttle()
    _mechanisms()
    if game.get("escort"):
        var hit:Rect2=_buttons.pulse
        var hold:bool=game.escort.following
        _plate(hit,Color("93eacc") if hold else GOLD,hold)
        var at:=hit.get_center()
        var ink:Color=Color("93eacc") if hold else WHITE
        for offset in [Vector2(0,-20),Vector2(-16,-11),Vector2(16,-11)]:
            var u:Vector2=at+offset
            _stroke(u+Vector2(-7,6),u,ink,2.)
            _stroke(u,u+Vector2(7,6),ink,2.)
        _text("СТРОЙ ВКЛ" if hold else "В СТРОЙ",at+Vector2(0,17),16,ink)
    elif _buttons.has("pulse") and not _driving():_pulse_key()
    if not game.free_flight and not _driving():
        _game_tokens()
        _ability("flare",["ЛТЦ","ДИПОЛИ","ЛОВУШКИ"][game.sortie.active.counter] if game.get("sortie") and game.sortie.live else "ЛОВУШКИ",game.flare_cd)
    elif game.get("range_mode")==true and not _driving():
        if _monitor_rect.has_area():
            var switch:Rect2=_buttons.flare
            var point:=switch.get_center()
            var enabled:bool=game.get("side_camera")==true
            var tone:=Color("8ddbf7") if enabled else DIM
            var prior:=_fade
            _fade*=_alpha("flare")
            _plate(switch,tone if enabled else EDGE,"side" in _held.values())
            _icon("camera",point-Vector2(0,12),28,tone)
            _text("ВИД   ВКЛ" if enabled else "ВИД   ВЫКЛ",point+Vector2(0,17),16,tone)
            _fade=prior
        var button:Rect2=_buttons.tag
        var ready:bool=game.arena!=null and game.arena.ready_to_drop
        _fade*=_alpha("tag")
        _plate(button,GOLD if ready else EDGE,ready)
        var c:=button.get_center()
        var arrow:=c-Vector2(0,11)
        draw_polyline(PackedVector2Array([arrow+Vector2(-10,-5),arrow+Vector2(0,5),arrow+Vector2(10,-5)]),_ink(GOLD if ready else DIM),3.,true)
        draw_line(arrow-Vector2(0,17),arrow+Vector2(0,5),_ink(GOLD if ready else DIM),3.,true)
        draw_line(c+Vector2(-13,2),c+Vector2(13,2),_ink(GOLD),1.6,true)
        _text("СБРОС",c+Vector2(0,20),16,GOLD if ready else WHITE)
    _fade=1.
    _extras()
    if game.get("air_effects") and not _watching():
        game.air_effects.layout(self)
        contacts.avoid=game.air_effects.notice_rect
    if not _watching():_marker()
    if game.get("rivals"):game.rivals.indicator(self)
    if _plot_rect.has_area():plot.paint(self,_plot_rect)
    if _mini_rect.has_area() and game.minimap:game.minimap.paint(self,_mini_rect)
    if _telemetry.has_area() and game.dynamics:
        var info:String=game.dynamics.info()
        if _rotor_display():
            if game.dynamics.fuel<=0.:info="Бак пуст  ·  Снижение"
            elif "М " in info:
                info="Бак %d%%  ·  Ветер %d м/с"%[ceili(game.dynamics.fuel*100),roundi(game.dynamics.wind.length())]
            elif info=="Для заправки убери тягу":info="Для заправки убери шаг"
        if info!="":
            _plate(_telemetry)
            _text(info,_telemetry.get_center(),16 if _width(info,16)<220 else 14,GOLD if game.dynamics.fuel<=.2 else DIM)
    if _diagnostics.has_area():_graph()
    if _buttons.has("status"):
        if _rotor_display():RotorUI.status(self,_buttons.status)
        else:game.condition.paint(self,_buttons.status,game.player.gear)
    var hint:=_display_hint(game.hint.strip_edges())
    var y:=a.y+(158. if _instruments_rect.has_area() else 94.)
    if game.get("up")!=null and game.up.has("aero") and game.up.aero.training:
        # Draw on top of the controls so their opaque fill cannot obscure the cue.
        if game.condition.expanded<=0.:game.up.aero.instructor.draw(game.up.aero,self)
        if _instruments_rect.has_area():return
        if hint!="" and _width(hint,20)<_reserved[1].size.x-52.:_message(hint,mid,a.y+94,GOLD)
        return
    if game.get("turnaround") and game.turnaround.active:
        game.turnaround.paint(self,y)
    elif not game.free_flight and game.warning > 0.:
        _message("ВНИМАНИЕ   /   %.1f с" % game.warning,mid,y,HOT)
    elif not hint.is_empty() and _width(hint,21)<_reserved[1].size.x-52. and not _instruments_rect.has_area():
        _message(hint,mid,a.y+94,GOLD)

    elif not hint.is_empty():
        _message(hint,mid,a.y+158,GOLD)

func _pulse_key(preview:=false):
    var hit:Rect2=_buttons.pulse
    var middle:=hit.get_center()
    var saved:=_fade
    var compact:bool=hit.size.x<124. or _option6("text",100)>110
    var stock=null if preview or not game.get("pulses") else game.pulses.stock
    var count:int=stock.remaining if stock else 600
    var heat:float=stock.heat if stock else 0.
    var locked:bool=stock!=null and stock.locked
    var warn:=heat>=80. or locked
    var held:bool=stock!=null and game.pulses.held
    _fade*=_alpha("pulse")*(1. if preview or game.phase=="flight" else .58)
    var ink:=Color("8cdad9").lerp(GOLD,clampf(heat/70.,0.,1.))
    if warn:ink=Color("ff816c")
    if count==0:ink=DIM
    _plate(hit,ink if warn or held else EDGE,held)
    var h:=hit.size.y
    _text(str(count),middle-Vector2(0,h*.205),20 if compact else 24,ink if warn else WHITE)
    var label:="ПУСТО" if count==0 else "ПЕРЕГРЕВ" if locked else "ЖАР  %d%%"%int(heat) if warn else "ПУЛЕМЁТ"
    _text(label,middle+Vector2(0,h*.095),13 if compact else 16,ink if warn or count==0 else WHITE)
    var start:=Vector2(hit.position.x+14.,hit.end.y-h*.165)
    var length:=Vector2(hit.size.x-28.,0.)
    draw_line(start,start+length,_ink(EDGE),4.)
    if heat>0.:draw_line(start,start+length*heat*.01,_ink(ink),4.)
    var mark:=start+length*.4
    draw_line(mark-Vector2(0,4),mark+Vector2(0,4),_ink(WHITE if locked else DIM),1.)
    if stock and game.pulses.hit_flash>0.:
        var hot:=Color(GOLD,clampf(game.pulses.hit_flash*6.,0.,1.))
        draw_line(hit.position+Vector2(16,6),hit.position+Vector2(hit.size.x-14,6),_ink(hot),3.)
    _fade=saved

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
    _plate(r,GOLD,true)
    _text("ПРОПУСТИТЬ",r.get_center()-Vector2(16,0),21)
    _icon("skip",r.get_center()+Vector2(78,0),29,GOLD)

func _mechanisms(preview:=false):
    var chart:Rect2=_buttons.chart
    var c:=chart.get_center()
    _plate(chart)
    _icon("chart",c+Vector2(-45,0),28,GOLD)
    _text("КАРТА",c+Vector2(15,0),18)
    var aero:Rect2=_buttons.acro
    if _rotor_display():RotorUI.hover_button(self,aero,preview)
    elif not preview and _taxi_option():
        _plate(aero,GOLD,_driving())
        _text("К ВЗЛЁТУ" if _driving() else "РУЛЕНИЕ",aero.get_center(),18,GOLD)
    else:
        var ac:bool=not preview and game.player.acro
        c=aero.get_center()
        _plate(aero,GOLD if ac else EDGE,ac)
        var tone:=GOLD if ac else DIM
        draw_circle(c+Vector2(-60,0),5,_ink(tone),ac,-1. if ac else 1.7,true)
        _text("ПИЛОТАЖ",c+Vector2(10,0),18,tone)
    if not preview and (looking or Input.is_key_pressed(KEY_V)):
        var saved:=_fade
        _fade=1.
        var indicator:=Vector2(_area.get_center().x,_area.end.y-110)
        _plate(Rect2(indicator-Vector2(91,20),Vector2(182,40)),GOLD)
        _text("ОБЗОР   %03d°"%roundi(fposmod(-rad_to_deg(game.looking.x),360.)),indicator,17,GOLD)
        _fade=saved
    if _rotor_display():
        RotorUI.presets(self,preview)
        RotorUI.mode_button(self,preview)
        return
    if not preview and _driving():
        for key in ["gear","flap"]:
            var r:Rect2=_buttons[key]
            var back:bool=key=="gear"
            var chosen:bool=game.ground_drive.reverse==back and game.throttle>.01
            var accent:=GOLD if chosen else WHITE
            _plate(r,GOLD if chosen else EDGE,chosen)
            var c2:=r.get_center()
            _icon("left" if back else "right",c2+Vector2(-r.size.x*.31,0),22,accent)
            _text("НАЗАД" if back else "ВПЕРЁД",c2+Vector2(14,0),18,accent)
        return
    if not preview and game.kind==2 and game.vehicle_id() not in [15,16]: return
    for key in ["gear","flap"]:
        var r:Rect2=_buttons[key]
        var gear:bool=key=="gear"
        var t:float=float(gear) if preview else (game.player.gear if gear else game.player.flap)
        var mid:=t>.001 and t<.999
        var col:=GOLD if mid else (Color("94e6be") if t>.5 else DIM)
        _plate(r,col if t>0 else EDGE,mid)
        col=_ink(col)
        c=r.position+Vector2(31,30)
        if gear:
            draw_line(c+Vector2(-14,-14),c+Vector2(14,-14),col,2.4,true)
            var axle:=c+Vector2(0,7)
            draw_line(c+Vector2(0,-14),axle,col,3.,true)
            draw_line(c+Vector2(-8,7),c+Vector2(8,7),col,3.,true)
            for x in [-8.,8.]:
                draw_line(axle+Vector2(x,-7),axle+Vector2(x,7),col,6.,true)
        else:
            var pivot:=c+Vector2(2,-4)
            draw_line(c-Vector2(16,4),pivot,col,4.,true)
            draw_line(pivot,pivot+Vector2(16,0).rotated(.25+.68*t),col,4.,true)
            draw_circle(pivot,4,col)
        _text("ШАССИ" if gear else "ЗАКРЫЛКИ",r.get_center()+Vector2(16,-11),17,WHITE)
        var state:=("%d%%"%roundi(t*100)) if mid else ("ВЫПУЩЕНЫ" if t>.5 else "УБРАНЫ")
        _text(state,r.get_center()+Vector2(16,11),15,Color(col,1.))
        if mid:
            draw_line(r.position+Vector2(8,60),r.position+Vector2(8+(r.size.x-16)*t,60),col,2)

func _message(s: String, x: float, y: float, color: Color) -> void:
    var px := 21
    var limit:=_reserved[1 if y-_area.position.y<130. else 2].size.x-48.
    while px > 13 and _width(s,px)>limit: px -= 1
    var w := _width(s,px)+48
    _plate(Rect2(x-w*.5,y-22,w,44),Color(color,.74))
    _text(s,Vector2(x,y),px,color)

func _key(key: String) -> void:
    var base:=_fade
    _fade*=_alpha(key)
    var r: Rect2 = _buttons[key]
    var held := key in _held.values()
    _plate(r,GOLD if held else EDGE,held)
    var ink := GOLD if held else WHITE
    if key == "pause":
        for dx in [-9,3]:
            draw_rect(Rect2(r.get_center()+Vector2(dx,-11),Vector2(6,22)),ink)
    else:
        _icon(key,r.get_center(),30,ink)
    _fade=base

func _instruments(a: Vector2, right: float, mid: float) -> void:
    var speed:=roundi(game.player.instrument_speed()*3.6)
    var altitude:=maxi(0,roundi(game.altitude))
    _plate(Rect2(a,Vector2(326,58)))
    _icon("speed",a+Vector2(29,29),26,GOLD)
    _text(str(speed),a+Vector2(84,28),29)
    _text("км/ч",a+Vector2(138,31),17,DIM)
    draw_line(a+Vector2(167,12),a+Vector2(167,46),EDGE,1.)
    _icon("alt",a+Vector2(194,29),24,GOLD)
    _text(str(altitude),a+Vector2(255,28),25 if altitude>=10000 else 29)
    _text("м",a+Vector2(304,31),18,DIM)
    if not game.free_flight:
        var t := Vector2(right-344,a.y)
        _plate(Rect2(t,Vector2(192,58)))
        _icon("score",t+Vector2(27,29),25,GOLD)
        _text("%d / %d" % [game.score,game.sortie.current.get("goal",5) if game.get("sortie") else 5],t+Vector2(72,28),22)
        for i in 3:
            var p := t+Vector2(115+i*20,38)
            var filled:=1. if i<game.lives else 0.
            if i==game.lives-1 and game.get("rivals"):
                filled-=float(game.rivals.lost_pips)/game.Rules.PIPS
            draw_line(p,p+Vector2(7,-18),EDGE,12,true)
            if filled>0.:draw_line(p,p+Vector2(7,-18)*filled,GOLD if filled>=1. else HOT,12,true)
    var score_space:bool=not game.free_flight or game.get("arena")!=null
    _compass(a.x+337.,right-(355. if score_space else 151.),mid,a.y)

const HEADINGS:=["С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ"]
const SHADE:=Color("080f19cf")
func _compass(left:float,right:float,mid:float,top:float):
    if right-left<100.:return
    var course:=fposmod(rad_to_deg(game.player.heading),360.)
    var scale:=clampf((right-left)/115.,3.8,7.6)
    var first:=ceili((course+(left-mid)/scale)/5.)
    var last:=floori((course+(right-mid)/scale)/5.)
    var y:=roundf(top+40.)
    for j in range(first,last+1):
        var x:=roundf(mid+(j*5.-course)*scale)
        if absf(x-mid)<43.:continue
        var major:=j%3==0
        var cardinal:=j%9==0
        var tick:=Vector2(x,y)
        var peak:=tick-Vector2(0,13 if major else 6)
        var colour:=GOLD if cardinal else WHITE if major else DIM
        draw_line(peak,tick,SHADE,3.8,true)
        draw_line(peak,tick,colour,1.8,true)
        if not major or x<left+17. or x>right-17. or absf(x-mid)<59.:continue
        var deg:=posmod(j*5,360)
        var label:String=HEADINGS[deg/45] if cardinal else "%03d"%deg
        _bearing(label,Vector2(x,top+14.),16,colour)
    _bearing("%03d°"%posmod(roundi(course),360),Vector2(mid,top+23.),28,WHITE)
    var c:=Vector2(mid,y+2.)
    for sign_x in [-1,1]:
        draw_line(c,c+Vector2(sign_x*7,6),SHADE,5.,true)
        draw_line(c,c+Vector2(sign_x*7,6),GOLD,3.,true)

func _bearing(label:String,at:Vector2,px:int,tint:Color):
    var pos:=(at+Vector2(-_width(label,px),_face.get_ascent(px)-_face.get_descent(px))*.5).round()
    draw_string_outline(_face,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,SHADE)
    draw_string(_face,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,tint)

func _joystick() -> void:
    if _joined_pedals():
        var bar:Rect2=_buttons.left.merge(_buttons.right)
        var save:=_fade
        _fade*=minf(_alpha("left"),_alpha("right"))
        var engaged:=absf(rudder)>.025
        var accent:=GOLD if engaged else DIM
        _plate(bar,GOLD if engaged else EDGE)
        var half:=bar.size.x*.405
        var pivot:=bar.get_center()
        draw_line(pivot-Vector2(half,0),pivot+Vector2(half,0),_ink(EDGE),2.)
        for i in range(-6,7):
            var x:=pivot+Vector2(half*i/6.,0.)
            var tick:=Vector2(0.,10. if i%3==0 else 4.)
            draw_line(x-tick,x+tick,_ink(DIM if not i else EDGE),1.25,true)
        var knob:=pivot+Vector2(clampf(rudder,-1.,1.)*half,0.)
        draw_line(pivot,knob,_ink(accent),3.)
        _plate(Rect2(knob-Vector2(15.,17.),Vector2(30.,34.)),accent,engaged)
        for i in [-4,0,4]:
            draw_line(knob+Vector2(i,-8),knob+Vector2(i,8),_ink(accent),1.4,true)
        for sign_x in [-1,1]:
            var mark:=pivot+Vector2(sign_x*(half+9.),0.)
            var t:=mark-Vector2(sign_x*5.,0.)
            draw_polyline(PackedVector2Array([t-Vector2(0,6),mark,t+Vector2(0,6)]),_ink(DIM),1.6,true)
        _fade=save
    else:
        _key("left")
        _key("right")
    var original:=_pad
    if _pad_finger:_pad=_neutral
    var base:=_fade
    _fade*=_alpha("stick")
    var z:float=_buttons.stick.size.x/(STICK_RADIUS*2.)
    draw_set_transform(_pad*(1.-z),0.,Vector2.ONE*z)
    var held := "stick" in _held.values()
    # Concentric, calibrated throw and a floating cyclic grip.
    var shade:=GOLD if held else WHITE
    draw_circle(_pad,95,_ink(Color("08111e85")),true,-1,true)
    draw_circle(_pad,95,_ink(EDGE),false,1.4,true)
    draw_circle(_pad,76,_ink(Color("0b1626a0")),true,-1,true)
    draw_circle(_pad,76,_ink(Color("c6dfff54")),false,1.,true)
    for i in 32:
        var angle:=i*TAU/32.
        var d:=Vector2.from_angle(angle)
        if i%8==0:
            draw_arc(_pad,95,angle-.19,angle+.19,12,_ink(Color(shade,.85)),2.7,true)
            draw_line(_pad+d*35,_pad+d*71,_ink(EDGE),1.2,true)
        draw_line(_pad+d*(78. if i%4==0 else 83.),_pad+d*88.,_ink(DIM if i%4==0 else EDGE),1.4,true)
    var p:=_pad+stick*76.
    if held and stick.length()>.08:
        draw_line(_pad,p,_ink(Color(GOLD,.72)),2.5,true)
        draw_circle(_pad,5.,_ink(GOLD),false,1.5,true)
        var a:=stick.angle()
        draw_arc(_pad,94.,a-.24,a+.24,22,_ink(GOLD),4.,true)
    draw_circle(p,34,_ink(Color("09101ed9")),true,-1,true)
    draw_circle(p,34,_ink(shade),false,1.8,true)
    draw_circle(p,29,_ink(Color("263548cd")),true,-1,true)
    draw_arc(p,28.,PI+0.2,TAU-.2,24,_ink(Color("bed8f585")),1.4,true)
    for i in [-1,0,1]:
        var v:=p+Vector2(0.,i*6.)
        draw_line(v-Vector2(13.,0.),v+Vector2(13.,0.),_ink(shade if i==0 else EDGE),2.,true)
    draw_set_transform(Vector2.ZERO)
    _fade=base
    _pad=original

func _throttle(value:float=-1.) -> void:
    var base:=_fade
    _fade*=_alpha("throttle")
    if value<0.:value=game.throttle
    var r: Rect2 = _buttons.throttle
    var rotor:=_rotor_display()
    var x:=r.get_center().x
    var start:=Vector2(x,r.position.y+70)
    var end:=Vector2(x,r.end.y-23)
    var marker:=end.lerp(start,value)
    var mid:=end.lerp(start,.5)
    var lever:=r.size.x*.356
    var held:bool="throttle" in _held.values()
    var taxi:bool=_driving()
    var jet:bool=not rotor and game.kind!=2 and not taxi
    var thrust:=HOT if jet and value>.93 else GOLD
    if rotor and absf(value-.5)<=RotorUI.Rotor.DETENT:thrust=RotorUI.accent(self)
    _plate(r,thrust if held else EDGE)
    _text("КМ/Ч" if taxi else "ШАГ" if rotor else "ТЯГА",Vector2(x,r.position.y+18),15,DIM)
    _text(str(roundi(25.*value)) if taxi else "%d%%"%roundi(value*100.),Vector2(x,r.position.y+42),21,thrust)
    var pitch:float=r.size.x*.07
    draw_line(start,end,_ink(Color("020509da")),pitch*2.7)
    for i in 21:
        var tick:=end.lerp(start,i*.05)
        for sign_x in [-1.,1.]:
            var d:=Vector2(sign_x*lever,0.)
            var col:=HOT if jet and i>=19 else DIM if i%5==0 else EDGE
            draw_line(tick+d*.41,tick+d*(1. if i%5==0 else .7),_ink(col),1.35,true)
    var zero:=mid if rotor else end
    draw_line(zero,marker,_ink(thrust),pitch)
    if rotor:
        for i in [-1.,1.]:
            var p:=mid+Vector2(i*(r.size.x*.5-5.),0.)
            draw_colored_polygon(PackedVector2Array([p+Vector2(0,6),p+Vector2(0,-6),p-Vector2(i*7,0)]),_ink(RotorUI.accent(self)))
    _plate(Rect2(marker-Vector2(lever,12),Vector2(lever*2.,24.)),thrust,true)
    for i in [-1.,0.,1.]:
        var at:=marker+Vector2(0.,i*4.)
        draw_line(at-Vector2(lever*.57,0),at+Vector2(lever*.57,0),_ink(thrust if i==0 else EDGE),2.)
    _fade=base*_alpha("brake")
    r=_buttons.brake
    _plate(r,HOT if brake else EDGE,brake)
    _text("СТОП" if rotor or taxi else "ТОРМОЗ",r.get_center(),15 if r.size.x<90. else 17,HOT if brake else WHITE)
    _fade=base

func _watching()->bool:
    return game.get("comet_view")!=null and game.comet_view.live

func _multiple()->bool:
    var ring=game.get("focus_ring")
    return ring!=null and ring.count>1 and not _watching()

func _game_tokens(preview:=false):
    if _buttons.has("cycle") and (preview or _multiple()):
        var b:Rect2=_buttons.cycle
        var mid:=b.get_center()
        var alpha:=_fade
        _fade*=_alpha("cycle")
        _plate(b,GOLD,"cycle" in _held.values())
        _icon("right",mid+Vector2(7,-10),21,GOLD)
        _icon("left",mid+Vector2(-7,-10),21,GOLD)
        _text("ЦЕЛЬ",mid+Vector2(0,12),14)
        _fade=alpha
    var view=game.get("comet_view")
    if _buttons.has("watch"):
        var rect:Rect2=_buttons.watch
        var on:bool=not preview and view!=null and view.letterbox()
        var col:=GOLD if on else WHITE
        var opacity:=_fade
        _fade*=_alpha("watch")
        _plate(rect,GOLD if on else EDGE,on)
        _icon("camera",rect.get_center()-Vector2(0,11),27,col)
        _text("НАЗАД" if on else "СЛЕДИТЬ",rect.get_center()+Vector2(0,16),15,col)
        _fade=opacity
    if not _rotor_display():
        var rack=game.craft.get("wing") if not preview and game.get("craft") else null
        _ability("tag","%s  %d/%d"%[game.sortie.live.guidance_name() if game.sortie.live else "ИК",rack.count,rack.capacity] if rack else "ИК",0. if preview else game.tag_cd,preview)
        return
    var r:Rect2=_buttons.tag
    var count:int=view.remaining if view and not preview else 60
    var holding:bool=count>0 and ("tag" in _held.values() or (view and view._keyboard))
    var accent:=GOLD if count>0 else DIM
    var previous:=_fade
    _fade*=_alpha("tag")
    _plate(r,accent,holding)
    var c:=r.get_center()
    _text(str(count),c-Vector2(0,12),28,accent)
    _text("РАКЕТЫ",c+Vector2(0,15),15,WHITE if count else DIM)
    var w:=r.size.x-32.
    var at:=Vector2(c.x-w*.5,r.end.y-11.)
    draw_line(at,at+Vector2(w,0),_ink(EDGE),3.)
    if count>0:draw_line(at,at+Vector2(w*count/60.,0),_ink(accent),3.)
    _fade=previous

func _ability(key: String, label: String, cooldown: float, preview:=false) -> void:
    var r: Rect2 = _buttons[key]
    var point := r.get_center()
    var base:=_fade
    _fade*=_alpha(key)
    var ready := cooldown <= 0.
    var accent := GOLD if key=="tag" and not preview and game.get("focus_ring") and game.focus_ring.ready else DIM
    var attention: bool = key == "flare" and not preview and game.warning > 0 and ready
    if attention: accent = HOT
    _plate(r,accent if ready else EDGE,key in _held.values() or attention)
    if ready:
        _icon(key,point-Vector2(0,12),40,accent)
    else:
        _text("%.1f с" % cooldown,point-Vector2(0,12),24,DIM)
    _text(label,point+Vector2(0,21),16 if r.size.y<88 else 19,WHITE if ready else DIM)
    _fade=base

func _clear_label(box:Rect2) -> bool:
    if not _area.encloses(box):return false
    for key in _buttons:
        if key=="skip" or (game.kind==2 and game.vehicle_id() not in [15,16] and key in ["gear","flap"]) or (key=="cycle" and not _multiple()):continue
        if box.intersects(_buttons[key]):return false
    if box.intersects(_reserved[0]):return false
    for i in range(6,_reserved.size()):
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

func _extras() -> void:
    _instruments_rect=Rect2()
    _alert_rect=Rect2()
    var p:Node3D=game.player
    if not _watching() and (_on(HORIZON) or _on(VECTOR)):_flight_scope(p)
    var go_home:=_on(RUNWAY) and not is_instance_valid(game.get("trial")) and not is_instance_valid(game.get("escort"))
    if not _rotor_display() and not _on(VARIO) and not _on(LOAD) and not _on(INCIDENCE) and not _on(CLOCK) and not go_home and not _terrain_alert:return
    var entries:=[LOAD,INCIDENCE,CLOCK,RUNWAY]
    var active: Array[int]=[]
    for key in entries:
        if _on(key) and (key!=RUNWAY or go_home):active.append(key)
    if _rotor_display():
        active.push_front(RotorUI.VS)
        if _reserved[1].size.x>=115.*(active.size()+1):active.push_front(RotorUI.MOTION)
    elif _on(VARIO):active.push_front(RotorUI.VS)
    if not active.is_empty():
        var band:=_reserved[1]
        var step:=minf(136.,band.size.x/active.size())
        var full:=Vector2(step*active.size(),52)
        _instruments_rect=Rect2(band.get_center()-full*.5,full)
        _plate(_instruments_rect)
        for i in active.size():
            var center:=_instruments_rect.position+Vector2(step*(i+.5),26.)
            if i:
                var edge:=center-Vector2(step*.5,0.)
                draw_line(edge-Vector2(0,15),edge+Vector2(0,15),EDGE,1.4)
            match active[i]:
                RotorUI.VS: RotorUI.vertical(self,center,step)
                RotorUI.MOTION: RotorUI.drift(self,center,step)
                LOAD:
                    _text("%+.1f G"%_load,center,20,HOT if absf(_load)>5. else WHITE)
                INCIDENCE:
                    var angle:=_incidence(p)
                    _text("УА %+.1f°"%angle,center,18,HOT if p.stalled else WHITE)
                CLOCK:
                    var time_label:=_elapsed(game.clock)
                    var px:=18 if time_label.length()<8 else 16
                    var watch:=center-Vector2(_width(time_label,px)*.5+5,0)
                    draw_circle(watch,9,GOLD,false,1.8,true)
                    draw_polyline(PackedVector2Array([watch+Vector2(0,-5),watch,watch+Vector2(4,2)]),GOLD,1.8,true)
                    _text(time_label,center+Vector2(12,0),px,WHITE)
                RUNWAY:
                    var right:Vector2=center+Vector2(13,0)
                    var arrow:=center-Vector2(step*.34,0.)
                    var dir:=Vector2.UP.rotated(_runway_bearing(p))
                    var across:=dir.orthogonal()*7.
                    if _on_strip(p.position):
                        draw_circle(arrow,9,GOLD,false,1.8,true)
                        draw_circle(arrow,3,GOLD)
                    else:
                        draw_colored_polygon(PackedVector2Array([arrow+dir*13.,arrow-dir*10.+across,arrow-dir*6.,arrow-dir*10.-across]),GOLD)
                    _text("ВПП",right-Vector2(0,10),14,GOLD)
                    _text(_format_distance(Vector2(p.position.x,p.position.z).length()),right+Vector2(0,9),16,WHITE)
    if _terrain_alert and _on(TERRAIN):
        # The alert has its own strip. Never displace the attitude reference.
        var c:=size*.5+Vector2(0.,-110.)
        _alert_rect=Rect2(c-Vector2(102.,19.),Vector2(204.,38.))
        _plate(_alert_rect,HOT)
        _text("РЕЛЬЕФ ВПЕРЕДИ" if _terrain_ahead else "МАЛАЯ ВЫСОТА",c,18,HOT)

func _stroke(a:Vector2,b:Vector2,c:Color,w:float=1.6):
    draw_line(a,b,Color(Color("071522cf"),c.a*.8),w+2.6,true)
    draw_line(a,b,c,w,true)

func _flight_scope(p:Node3D) -> void:
    var center:=size*.5
    var ink:=Color("d4f5ff")
    if _on(HORIZON):
        var axis:=Vector2.RIGHT.rotated(-p.roll)
        var down:=Vector2.DOWN.rotated(-p.roll)
        var degrees:=rad_to_deg(p.pitch)
        var nearest_tick:=roundi(degrees/10.)
        # Rotate the pitch ladder around the optical centre of the viewport.
        # Leave room for the stationary reference and the flight-path icon.
        for j in range(nearest_tick-2,nearest_tick+3):
            var angle:=10*j
            if absi(angle)>90:continue
            var delta:float=(degrees-angle)*3.95
            if absf(delta)>63.:continue
            var start:=center+down*delta
            var alpha:=1.-smoothstep(46.,64.,absf(delta))
            var col:=Color(ink,alpha)
            var outer:=64. if angle==0 else 51.
            for side in [-1.,1.]:
                var step:Vector2=axis*side
                var a:Vector2=start+step*30.
                var b:Vector2=start+step*outer
                if angle>=0:_stroke(a,b,col)
                else:
                    _stroke(a,a+step*8.,col)
                    _stroke(b-step*8.,b,col)
                _stroke(b,b+down*(4. if angle>=0 else -4.),col)
            if absf(delta)<49.:
                _text(str(angle),start-axis*(outer+18.),14,col)
        for side in [-1.,1.]:
            var a:Vector2=center+Vector2(9.*side,0.)
            _stroke(a,center+Vector2(side*23.,0.),GOLD,2.2)
            _stroke(a,center+Vector2(0.,5.),GOLD,2.2)
        draw_circle(center,2.4,GOLD)
        _text("%+d°"%roundi(degrees),center+Vector2(112.,0.),18,ink)
        if p.acro and p.airborne:
            var vertical:="%+d м/с"%roundi(p.velocity.y)
            _text(vertical,center+Vector2(109.,22.),14,GOLD)
    if _on(VECTOR) and p.airborne and p.velocity.length_squared()>4.:
        var offset:=_flight_offset(p)
        var c:=center+offset
        var accent:=GOLD if offset.length()>=24.95 else Color("8ef1ca")
        for size_mul in [2,1]:
            var tone:=Color("071522e0") if size_mul>1 else accent
            draw_circle(c,6,tone,false,2.*size_mul,true)
            for d in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
                draw_line(c+d*6.,c+d*12.,tone,2.*size_mul,true)

func _flight_offset(p:Node3D) -> Vector2:
    var local:Vector3=p.basis.transposed()*p.velocity.normalized()
    var dir:=Vector2(local.x,-local.y)
    if dir.length_squared()<.000001 and local.z>0.:return Vector2.DOWN*25.
    var travel:=atan2(dir.length(),-local.z)
    return dir.normalized()*minf(25.,rad_to_deg(travel)*1.6)
