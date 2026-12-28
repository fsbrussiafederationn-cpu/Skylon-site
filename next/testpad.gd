extends Control
const F=preload("res://fonts/Onest.ttf")
var touches:={}
var m
var first:=-1
var center:=Vector2.ZERO
var raw:=Vector2.ZERO
var maximum:=0
var smooth:=Vector2.ZERO
func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_IGNORE
func _draw():
    var s:=size*.5
    draw_rect(Rect2(Vector2.ZERO,size),Color("0d1722"))
    draw_string(F,Vector2(45,69),"ПРОВЕРКА КАСАНИЙ     /     Одновременно %d     ·     Макс. %d"%[touches.size(),maximum],0,-1,25)
    draw_rect(Rect2(size.x-204,22,166,68),Color("4b3b2b"))
    draw_string(F,Vector2(size.x-168,65),"Закрыть",0,-1,24)
    draw_string(F,Vector2(45,122),"Веди первым пальцем. Белая точка — палец, золотая — отклик.",0,-1,22,Color("abcde3"))
    var a:=s+Vector2(-172,162)
    draw_rect(Rect2(a-Vector2(0,330),Vector2(330,330)),Color("22303c"))
    draw_line(a,a+Vector2(330,-330),Color("516d83"),2)
    var prev:=a
    for i in range(1,101):
        var v:Vector2=m.shape(Vector2(i*.01,0))
        var p:=a+Vector2(3.3*i,-v.length()*330.)
        draw_line(prev,p,Color("f7c581"),2,true)
        prev=p
    draw_circle(a+Vector2(raw.length(),-smooth.length())*330.,7,Color.WHITE)
    if touches.has(first):
        draw_circle(center,130,Color("8aadcf"),false,2.,true)
        draw_line(center,center+smooth*130,Color("f9ba70"),3)
        draw_circle(center+smooth*130,12,Color("f9ba70"))
    for id in touches:
        var p:Vector2=touches[id]
        draw_circle(p,41,Color("66bdff52"))
        draw_circle(p,8,Color.WHITE)
        draw_string(F,p+Vector2(15,-9),str(id+1),0,-1,20)
func _input(e):
    if is_queued_for_deletion():return
    get_viewport().set_input_as_handled()
    if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:back()
    if not (e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouseButton or e is InputEventMouseMotion):return
    var p:Vector2=e.position
    var id:int=e.index if e is InputEventScreenTouch or e is InputEventScreenDrag else 0
    if e is InputEventScreenTouch or e is InputEventMouseButton:
        if not e.pressed:
            touches.erase(id)
            if first==id:first=-1
        elif p.x>size.x-204 and p.y<96:back()
        else:
            touches[id]=p
            if first<0:
                first=id
                center=p
    if id in touches:
        touches[id]=p
        if id==first:
            raw=((p-center)/130.).limit_length()
            smooth=m.shape(raw)
        maximum=maxi(maximum,touches.size())
    queue_redraw()
func back():
    get_parent().editor=null
    m.g.plus.present()
    queue_free()
