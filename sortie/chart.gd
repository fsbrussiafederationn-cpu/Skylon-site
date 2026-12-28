extends Control
## The enlarged theatre has its own scale and waypoint. Editing it never
## overwrites the pilot's saved navigation route in a regular region.
const FontFace=preload("res://fonts/NotoSansDisplay.ttf")
const GRID:=Color("d4eef82c")
const WHITE:=Color("e7f2fe")
const SKY:=Color("92d4ff")
const GOLD:=Color("ffc373")
const MINT:=Color("81edcb")
const INK:=Color("0a141e")
const MAP:=Rect2(0,0,594,594)
var game
var _chart:Texture2D
var _origin:=Vector2.ZERO
var _scale:=1.
var _pick:=-2
var _held:=-8
var _font:=FontVariation.new()
var _id:=-2
var _status:=""

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _font.base_font=FontFace
    _font.variation_opentype={0x77676874:660.}
    _chart=game.sortie.field.chart_texture()
    var a=game.arena
    _pick=-1 if a.homeward else a.nearest

func _pt(v:Vector3)->Vector2:
    return MAP.get_center()+Vector2(v.x,v.z)*MAP.size.x/300000.

func _label(pos:Vector2,s:String,z:int,col:Color,limit:=448.,align:=HORIZONTAL_ALIGNMENT_LEFT):
    draw_string(_font,pos,s,align,limit,z,col)

func _key(y:int,label:String,hot:bool):
    var col:=GOLD if hot else SKY
    var r:=Rect2(636,y,435,62)
    draw_rect(r,Color("483324") if hot else Color("152737"))
    draw_rect(r,col if hot else Color("416682"),false,1.3)
    _label(r.position+Vector2(0,39),label,20,col,r.size.x,HORIZONTAL_ALIGNMENT_CENTER)

func _draw():
    draw_rect(Rect2(Vector2.ZERO,size),Color("060d16f9"))
    _scale=minf((size.x-88.)/1080.,(size.y-64.)/594.)
    _origin=(size-Vector2(1080.,594.)*_scale)*.5
    draw_set_transform(_origin,0.,Vector2.ONE*_scale)
    var a=game.arena
    var pos:Vector3=game.player.position
    draw_texture_rect(_chart,MAP,false)
    draw_rect(MAP,GRID,false,2.)
    for j in 10:
        var d:=MAP.size.x*j/10.
        draw_line(Vector2(d,0.),Vector2(d,MAP.size.y),GRID)
        draw_line(Vector2(0.,d),Vector2(MAP.size.x,d),GRID)
    var dest:Vector3=a.centers[_pick] if _pick>=0 else Vector3.ZERO
    var p:=_pt(pos)
    var at:=_pt(dest)
    draw_dashed_line(p,at,GOLD,2.,10.,true,true)
    for j in a.TOTAL:
        var pt:=_pt(a.centers[j])
        var col:=GOLD if j==_pick else WHITE if a.hp[j] else Color("96a7ab")
        draw_circle(pt,21.,INK,true,-1.,true)
        draw_arc(pt,21.,0.,TAU,32,col,2. if _pick==j else 1.,true)
        _label(pt+Vector2(-22,6),"%02d"%(j+1) if a.hp[j] else "×",17,col,44,HORIZONTAL_ALIGNMENT_CENTER)
        for k in a.hp[j]:draw_rect(Rect2(pt+Vector2(-19+k*10.,25.),Vector2(8,3)),GOLD)
    var home:=MAP.get_center()
    draw_circle(home,23.,INK)
    _label(home+Vector2(-26,6),"ВПП",16,MINT,52,HORIZONTAL_ALIGNMENT_CENTER)
    draw_arc(at,29.,0.,TAU,44,GOLD,2.,true)
    var dir:=Vector2.UP.rotated(game.player.heading)
    var side:=dir.orthogonal()
    draw_colored_polygon(PackedVector2Array([p+dir*16,p-dir*8+side*9,p-dir*4,p-dir*8-side*9]),MINT)
    _label(Vector2(12,21),"СЕВЕР   /   300 × 300 КМ",13,SKY)
    _label(Vector2(636,26),"ВОЕННЫЕ БАЗЫ     /     %02d ИЗ 20"%a.cleared,18,GOLD)
    _label(Vector2(636,90),a.TITLES[_pick] if _pick>=0 else "СВОЙ АЭРОДРОМ",33,WHITE)
    _label(Vector2(636,134),"По прямой   %.1f км"%(pos.distance_to(dest)*.001),23,SKY)
    _label(Vector2(636,192),"Осталось   %d%%  •  База %02d"%[a.hp[_pick]*25,_pick+1] if _pick>=0 else "Здесь можно пополнить запас",21,WHITE)
    _label(Vector2(636,233),"%s   ×%d из %d"%[a.Plan.FAB[a.fab],a.stock,a.capacity],22,WHITE)
    _label(Vector2(636,284),"Выбери базу на карте или вернись домой.",18,SKY)
    _label(Vector2(636,313),"Для пополнения остановись и убери тягу.",18,SKY)
    _label(Vector2(636,355),_status,17,GOLD)
    _key(380,"НА СВОЙ АЭРОДРОМ",_pick==-1)
    _key(456,"К БЛИЖАЙШЕЙ БАЗЕ",false)
    _key(532,"ПРОДОЛЖИТЬ ПОЛЁТ   ›",true)

func _hit(p:Vector2)->int:
    if p.x>=636. and p.x<1071.:
        for i in 3:
            if absf(p.y-(411.+76.*i))<33.:return -1-i
    if MAP.get_center().distance_to(p)<38.:return -1
    for i in game.arena.TOTAL:
        if _pt(game.arena.centers[i]).distance_to(p)<39.:return i
    return -8

func _choose(id:int):
    var a=game.arena
    if id==-3:back()
    elif id==-2:
        a.selected=-1
        a.homeward=false
        a._select()
        _pick=a.nearest
        _status="Выбрана ближайшая база"
    elif id>=-1:
        if id>=0 and a.hp[id]==0:
            _status="База уже разрушена"
        else:
            _pick=id
            a.selected=id
            a.homeward=id<0
            a._select()
            _status="Маршрут изменён"
    queue_redraw()

func _input(e):
    if e is InputEventKey and e.pressed and e.keycode in [KEY_ESCAPE,KEY_M]:
        get_viewport().set_input_as_handled()
        back()
        return
    if not (e is InputEventScreenTouch or e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT):return
    var finger:int=e.index if e is InputEventScreenTouch else -1
    var id:=_hit((e.position-_origin)/_scale)
    if e.pressed:
        _id=finger
        _held=id
    elif finger==_id:
        if _held==id and not e.canceled:_choose(id)
        _id=-2
    get_viewport().set_input_as_handled()

func back():
    game.resume()
