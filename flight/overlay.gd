extends Control
## Reuse the HUD's font and metal panels. CanvasItem.draw runs in the HUD's
## draw pass, so all elements share its logical coordinates and safe insets.
const Graphics := preload("res://flight/graphics.gd")
var game

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    get_parent().draw.connect(_render)

func _render() -> void:
    if game.paused or game.phase not in ["taxi","runway","flight"]: return
    var hud = get_parent()
    var area:Rect2 = hud._area
    if game.show_fps:
        var fps := "%d FPS" % roundi(Engine.get_frames_per_second())
        var start := Vector2(area.position.x+4,area.end.y+11)
        var width:float = hud._width(fps,15)
        hud.draw_rect(Rect2(start-Vector2(4,10),Vector2(width+8,20)),Color("070e1bcc"))
        hud._text(fps,start+Vector2(width*.5,0),15,hud.DIM)
    if game.phase=="taxi" or game.get("escort"): return
    if game.toast_left>0. and not hud.looking and not Input.is_key_pressed(KEY_V):
        var pos := Vector2(area.get_center().x,area.end.y-110)
        var px := 19
        while px>14 and hud._width(game.toast,px)>378.: px-=1
        var half := Vector2(hud._width(game.toast,px)*.5+16,20)
        hud._plate(Rect2(pos-half,half*2),hud.GOLD,true)
        hud._text(game.toast,pos,px,hud.GOLD)
    elif is_instance_valid(game.trial) and not hud.looking and not Input.is_key_pressed(KEY_V):
        var tip:String=game.trial.guidance() if game.trial.has_method("guidance") else ""
        if not tip.is_empty():
            var center:=Vector2(area.get_center().x,area.end.y-110)
            hud._plate(Rect2(center-Vector2(190,20),Vector2(380,40)),hud.GOLD)
            _fit(hud,tip,center,19,hud.GOLD,360)
    elif game.nav.active(game) and not hud.looking and not Input.is_key_pressed(KEY_V):
        _guide(hud,area)
    var box:=Vector2(area.end.x-344,area.position.y)
    if is_instance_valid(game.trial):
        _gates(hud,box)
    elif game.free_flight and game.expedition!=null and not game.expedition.won:
        hud._plate(Rect2(box,Vector2(192,58)))
        var title:String=game.expedition.LIST[game.contract][0]
        _fit(hud,title,box+Vector2(96,17),18,hud.GOLD,178)
        _fit(hud,game.expedition.progress(),box+Vector2(96,40),17,hud.WHITE,178)

func _fit(hud,text:String,center:Vector2,px:int,color:Color,width:int):
    while px>11 and hud._width(text,px)>width:px-=1
    hud._text(text,center,px,color)

func _guide(hud,area:Rect2):
    var course:Vector2=game.nav_points[game.nav.cursor]-game.nav.location(game)
    var bearing:=atan2(course.x,-course.y)
    var turn:float=angle_difference(game.player.heading,bearing)
    var point:=Vector2(area.get_center().x,area.end.y-110)
    var cyan:=Color("89dfed")
    hud._plate(Rect2(point-Vector2(194,20),Vector2(388,40)),cyan)
    var dir:=Vector2.UP.rotated(turn)
    var side:=dir.orthogonal()
    var c:=point-Vector2(169,0)
    hud.draw_colored_polygon(PackedVector2Array([c+dir*13,c-dir*9+side*9,c-dir*5,c-dir*9-side*9]),cyan)
    var label:="№%d/%d   %03d°    %s    ≈ %s"%[game.nav.cursor+1,game.nav_points.size(),
        posmod(roundi(rad_to_deg(bearing)),360),hud._format_distance(course.length()),game.nav.eta(game,course.length())]
    _fit(hud,label,point+Vector2(15,0),19,cyan,326)
    if area.size.x>=964:
        # Keep the pointer inside the heading scale even for a turn > 45°.
        var tip:=Vector2(area.get_center().x+clampf(rad_to_deg(turn)*2.4,-108.,108.),area.position.y-7.)
        hud.draw_colored_polygon(PackedVector2Array([tip+Vector2(-11,-7),tip+Vector2(11,-7),tip+Vector2(0,6)]),Color("0d151fd9"))
        hud.draw_colored_polygon(PackedVector2Array([tip+Vector2(-7,-5),tip+Vector2(7,-5),tip+Vector2(0,4)]),cyan)

func _gates(hud,p:Vector2) -> void:
    var trial = game.trial
    var delta:Vector3 = trial.target-game.player.global_position
    var meters := delta.length()
    var distance:String = hud._format_distance(meters)
    var center := p+Vector2(28,29)
    # Ground track to the gate relative to the pilot's course. It still points
    # home after a miss and stays readable while the camera looks around.
    var course:float = atan2(delta.x,-delta.z)-game.player.heading
    var direction := Vector2.UP.rotated(course)
    var right := direction.orthogonal()
    hud._plate(Rect2(p,Vector2(192,58)))
    hud.draw_circle(center,18,hud.EDGE,false,1.35,true)
    hud.draw_colored_polygon(PackedVector2Array([center+direction*14,
        center-direction*10+right*8,center-direction*5,center-direction*10-right*8]),hud.GOLD)
    hud._text("%d/%d"%[trial.passed,trial.total],p+Vector2(81,16),17,hud.GOLD)
    hud._text(distance,p+Vector2(145,16),17,hud.DIM)
    var clock := Graphics.format_time(trial.elapsed) if trial.passed>0 else "00:00.00"
    hud._text(clock,p+Vector2(114,39),23,hud.WHITE)
