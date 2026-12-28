extends Control
## Cross-section of the actual route, using the same terrain and height
## samples as the two aircraft. The chart pauses the flight like the atlas.
const Deck=preload("res://lobby/deck.gd")
const FACE=preload("res://fonts/Onest.ttf")
const BOARD:=Vector2(1128.,642.)
const EXIT:=Rect2(750,534,330,68)
const FG:=Deck.ICE
const MUTED:=Deck.BLUE
const AMBER:=Deck.HOT
const BLUE:=Deck.LIGHT
var game
var heading:=FontVariation.new()
var _scale:=1.
var _origin:=Vector2.ZERO
var _pointer:=-2

func _ready():
    heading.base_font=FACE
    heading.variation_opentype={0x77676874:760}
    set_anchors_and_offsets_preset(PRESET_FULL_RECT)
    mouse_filter=MOUSE_FILTER_STOP
    resized.connect(queue_redraw)

func back():
    if not is_queued_for_deletion() and game.paused:game.resume()

func _input(e):
    if is_queued_for_deletion() or not game.paused:return
    if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ESCAPE,KEY_M,KEY_ENTER]:
        get_viewport().set_input_as_handled()
        back()
        return
    if not (e is InputEventScreenTouch or e is InputEventMouseButton):return
    if e is InputEventMouseButton and (e.button_index!=MOUSE_BUTTON_LEFT or e.device==-1):return
    var i:int=e.index if e is InputEventScreenTouch else -1
    var p:Vector2=(get_local_mouse_position() if e is InputEventMouseButton else e.position)
    var inside:=EXIT.has_point((p-_origin)/_scale)
    get_viewport().set_input_as_handled()
    if e.pressed:
        if inside and _pointer==-2:_pointer=i
    elif i==_pointer:
        _pointer=-2
        if inside and not e.canceled:back()
    queue_redraw()

func _type(t:String,x:float,y:float,px:int,col:Color=FG,bold:=false,align:=HORIZONTAL_ALIGNMENT_LEFT,w:=-1.):
    draw_string(heading if bold else FACE,Vector2(x,y),t,align,w,px,col)

func _pt(m:float,h:float)->Vector2:
    return Vector2(59.+1010.*m/500000.,356.-h*.028)

func _draw():
    if not is_instance_valid(game.escort):return
    var e=game.escort
    var box:Rect2=game.hud._area
    _scale=minf(box.size.x/BOARD.x,box.size.y/BOARD.y)
    _origin=(box.get_center()-BOARD*_scale*.5).round()
    draw_rect(Rect2(Vector2.ZERO,size),Color("03070ece"))
    draw_set_transform(_origin,0.,Vector2.ONE*_scale)
    Deck.panel(self,Rect2(Vector2.ZERO,BOARD),false,false,false,0.,19.)
    var stops:Array=Deck.ROUTES[game.region]
    _type("СОПРОВОЖДЕНИЕ   /   BOEING 1383",44,62,31,FG,true)
    _type("500 КМ    /    ПАУЗА",701,60,21,AMBER,true,HORIZONTAL_ALIGNMENT_RIGHT,376.)
    _type(stops[0].to_upper(),57,139,23,BLUE,true)
    _type(stops[1].to_upper(),710,139,23,FG,true,HORIZONTAL_ALIGNMENT_RIGHT,358.)
    var fill:=PackedVector2Array([_pt(0.,0.)])
    var pts:=PackedVector2Array()
    for i in 201:
        var d:=2500.*i
        var route:Vector3=e._at(d)
        pts.append(_pt(d,route.y))
        fill.append(_pt(d,maxf(30.,e.land.height(route.x,d))))
    fill.append(_pt(500000.,0.))
    draw_colored_polygon(fill,Color("3d596f"))
    draw_polyline(pts,Color("8299b2"),2.,true)
    for i in 6:
        var x:=_pt(i*100000.,0.).x
        draw_dashed_line(Vector2(x,163.),Vector2(x,364.),Color("cbe4ff44"),1.,6.)
        draw_circle(pts[i*40],4.,MUTED)
        _type(str(i*100)+" км",x-40.,391.,16,MUTED,false,HORIZONTAL_ALIGNMENT_CENTER,80.)
    var m:float=e.metres
    var cur:=_pt(m,e.liner.position.y)
    var done:=pts.slice(0,floori(m/2500.)+1)
    done.append(cur)
    draw_polyline(done,BLUE,3.,true)
    draw_line(cur,Vector2(cur.x,360.),Color("8dd9faad"),1.5)
    draw_circle(cur,19.,Color("0d1928"))
    draw_arc(cur,19.,0.,TAU,36,BLUE,2.,true)
    var plane:=PackedVector2Array([Vector2(14,0),Vector2(-10,9),Vector2(-6,0),Vector2(-10,-9)])
    for i in plane.size():plane[i]+=cur
    draw_colored_polygon(plane,FG)
    var sec:=ceili((e.DISTANCE-m)/e.SPEED)
    var values:=["%.1f км"%(m*.001),"%.1f км"%((e.DISTANCE-m)*.001),"%02d:%02d"%[sec/60,sec%60],"%d м"%roundi(e.distance)]
    var titles:=["ПРОЙДЕНО","ДО ГОРОДА","ОСТАЛОСЬ","ДО БОРТА"]
    for i in 4:
        _type(titles[i],56+269*i,447,17,MUTED)
        _type(values[i],56+269*i,488,30,BLUE if i==0 else FG,true)
    _type("Сопровождай лайнер в пределах 3 км. На возврат есть 30 с.",54,555,20,FG)
    _type("Игра сохраняет маршрут каждые 10 км в пределах зоны.",54,588,18,MUTED)
    Deck.panel(self,EXIT,true,_pointer!=-2,true)
    _type("ПРОДОЛЖИТЬ    »",EXIT.position.x,577,25,FG,true,HORIZONTAL_ALIGNMENT_CENTER,EXIT.size.x)
