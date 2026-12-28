extends RefCounted
## Shared material and atlases for the mobile menu. Positions are logical pixels.
## All nine-slice controls use short diagonal cuts and a narrow top highlight.
const SCENES := preload("res://lobby/panoramas.png")
const AWARDS := preload("res://lobby/badges.png")
const ART := [
    Rect2(61,27,299,330), Rect2(383,17,344,341),
    Rect2(746,26,310,322), Rect2(1072,28,345,325),
    Rect2(43,367,326,337), Rect2(372,365,364,328),
    Rect2(739,375,315,316), Rect2(1084,375,315,318),
    Rect2(44,715,317,331), Rect2(390,714,319,332),
    Rect2(737,715,329,330), Rect2(1133,708,226,344)
]
static func outline(r:Rect2,cut:float)->PackedVector2Array:
    var p:=r.position
    var e:=r.end
    var c:=clampf(cut,0.,minf(r.size.x,r.size.y)*.45)
    if c<=0.:return PackedVector2Array([p,Vector2(e.x,p.y),e,Vector2(p.x,e.y)])
    return PackedVector2Array([
        Vector2(p.x+c,p.y),Vector2(e.x-c,p.y),Vector2(e.x,p.y+c),Vector2(e.x,e.y-c),
        Vector2(e.x-c,e.y),Vector2(p.x+c,e.y),Vector2(p.x,e.y-c),Vector2(p.x,p.y+c)
    ])

static func rim(s:CanvasItem,r:Rect2,cut:float,color:Color,width:=1.):
    var line:=outline(r,cut)
    line.append(line[0])
    s.draw_polyline(line,color,width,true)

static func _picture(s:CanvasItem,rect:Rect2,source:Rect2,tex:Texture2D,cut:float,tint:=Color.WHITE):
    var pts:=outline(rect,cut)
    var uv:=PackedVector2Array()
    for p in pts:uv.append((source.position+(p-rect.position)/rect.size*source.size)/tex.get_size())
    s.draw_colored_polygon(pts,tint,uv,tex)

static func finish(s:CanvasItem,pts:PackedVector2Array,top:Color,base:Color,edge:Color):
    var colors:=PackedColorArray([top,top,top.lerp(base,.18),base,base,base,base.lerp(top,.18),top])
    s.draw_polygon(pts,colors)
    var path:=pts.duplicate()
    path.append(pts[0])
    s.draw_polyline(path,edge,1.,true)
    s.draw_line(pts[0]+Vector2.DOWN,pts[1]+Vector2.DOWN,Color("f7fbff25"),1.)
    s.draw_line(pts[4]+Vector2.DOWN,pts[5]+Vector2.DOWN,Color("00030d88"),1.)

static func draw(surface:CanvasItem,r:Rect2,gold:bool,pressed:=false):
    var cut:=minf(r.size.y*.18,10.)
    var p:=r.position
    var e:=r.end
    var pts:=PackedVector2Array([
        Vector2(p.x+cut,p.y),Vector2(e.x-2.,p.y),Vector2(e.x,p.y+2.),Vector2(e.x,e.y-cut),
        Vector2(e.x-cut,e.y),Vector2(p.x+2.,e.y),Vector2(p.x,e.y-2.),Vector2(p.x,p.y+cut)])
    var upper:=Color("ffe0a6") if gold else Color("27303ef3")
    var lower:=Color("dda262") if gold else Color("0d131bee")
    finish(surface,pts,upper.darkened(.21) if pressed else upper,lower.darkened(.13) if pressed else lower,Color("fff0c8aa") if gold else Color("9facbf86"))

static func badge(surface:CanvasItem,rect:Rect2,id:int,tint:=Color.WHITE):
    var src:Rect2=ART[clampi(id,0,ART.size()-1)]
    var fit:=src.size*minf(rect.size.x/src.size.x,rect.size.y/src.size.y)
    surface.draw_texture_rect_region(AWARDS,Rect2(rect.get_center()-fit*.5,fit),src,tint)

static func stamp(surface:CanvasItem,rect:Rect2,id:int,unlocked:bool):
    badge(surface,rect,6+clampi(id,0,4),Color.WHITE if unlocked else Color(.6,.65,.71,.86))
    if unlocked:surface.draw_arc(rect.get_center(),minf(rect.size.x,rect.size.y)*.484,0,TAU,64,Color("ffc15a"),2.6,true)

static func landscape(surface:CanvasItem,rect:Rect2,id:int,cut:=10.):
    var col:=posmod(id,3)
    var src:=Rect2(col*620+3,284 if id<3 else 566,614,275)
    var fit:=rect.size*minf(src.size.x/rect.size.x,src.size.y/rect.size.y)
    _picture(surface,rect,Rect2(src.get_center()-fit*.5,fit),SCENES,cut)

static func aircraft(surface:CanvasItem,rect:Rect2,id:int,cut:=12.):
    _picture(surface,rect,Rect2(id*620+3,3,614,275),SCENES,cut)
