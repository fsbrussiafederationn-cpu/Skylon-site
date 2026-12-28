extends Control
## A small, once-rendered decal atlas. Both jets and the biplane share the
## airframe's existing UV-independent projection, including the moving rudder.
const FONT=preload("res://fonts/Onest.ttf")
var pilot_name:=""
var emblem:=0

func _draw():
    var stroke:=Color("0d1925")
    var ink:=Color("f7ede0")
    var size_px:=66
    while size_px>20 and FONT.get_string_size(pilot_name,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x>493:size_px-=1
    var y:=47.+size_px*.34
    draw_string_outline(FONT,Vector2(1,y),pilot_name,HORIZONTAL_ALIGNMENT_CENTER,510,size_px,8,stroke)
    draw_string(FONT,Vector2(1,y),pilot_name,HORIZONTAL_ALIGNMENT_CENTER,510,size_px,ink)
    var at:=Vector2(256,165)
    var edges:int=[4,8,3,6,10,6][emblem]
    draw_circle(at,57.,stroke,true,-1,true)
    draw_arc(at,52,0,TAU,64,ink,3.,true)
    var points:=PackedVector2Array()
    for i in edges:
        var v:=Vector2.UP.rotated(i*TAU/edges)
        var r:=34 if i%2==0 or emblem in [0,2,3,5] else 14
        points.append(at+v*r)
    draw_colored_polygon(points,ink)
    draw_circle(at,10,stroke)
    draw_circle(at,5,ink)
    if emblem==3:draw_arc(at,41,0,TAU,40,ink,3.,true)
    for side in [-1,1]:
        for j in 3:
            var a:=at+Vector2(side*(55-j*3),-10+j*11)
            var b:=a+Vector2(side*(44-j*11),-9)
            if emblem==5:
                a=at+Vector2(side*(52-j*7),14+j*11)
                b=a+Vector2(side*21,-12)
            draw_line(a,b,stroke,10.,true)
            draw_line(a,b,ink,5.,true)
