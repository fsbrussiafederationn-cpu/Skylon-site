extends RefCounted
## Artwork and typography shared by the pilot ID and the career tab strip.
## Drawn only on demand. No additional viewports, timers or per-frame textures.
const Metal=preload("res://lobby/metal.gd")
const FONT=preload("res://fonts/Onest.ttf")
const INK:=Color("100e0b")
const WHITE:=Color("f6f7fa")
const GOLD:=Color("ffd38b")
const ICONS:={
    "back":preload("res://lobby/icons/chevron-left.svg"),
    "next":preload("res://lobby/icons/chevron-right.svg"),
    "settings":preload("res://lobby/icons/settings.svg"),
    "tasks":preload("res://lobby/icons/badge-check.svg"),
    "calendar":preload("res://lobby/icons/calendar-days.svg"),
    "chart":preload("res://lobby/icons/chart-no-axes-column-increasing.svg"),
    "photo":preload("res://lobby/icons/camera.svg"),
    "check":preload("res://lobby/icons/check.svg"),
    "plane":preload("res://lobby/icons/plane.svg"),
    "award":preload("res://lobby/icons/medal.svg")
}
var _fonts:={}

func _font(weight:int)->Font:
    if not _fonts.has(weight):
        var f:=FontVariation.new()
        f.base_font=FONT
        f.variation_opentype={0x77676874:float(weight)}
        _fonts[weight]=f
    return _fonts[weight]

func _fit(font:Font,caption:String,pt:int,available:float)->int:
    while pt>13 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>available:
        pt-=1
    return pt

func title(s:Control,pos:Vector2,caption:String,pt:int,tint:Color,width:float,align:=HORIZONTAL_ALIGNMENT_LEFT,weight:=770):
    var font:=_font(weight)
    pt=_fit(font,caption,pt,width)
    s.draw_string(font,pos+Vector2(1,2),caption,align,width,pt,Color("000000af"))
    s.draw_string(font,pos,caption,align,width,pt,tint)

func button(s:Control,r:Rect2,caption:String,symbol:String,on:bool,pressed:bool,pt:int,enabled:=true):
    Metal.draw(s,r,on,pressed)
    var font:=_font(820 if on else 730)
    var tint:=INK if on else (WHITE if enabled else Color("98a5af"))
    var extent:=minf(r.size.y*.61,pt*1.35) if symbol!="" else 0.
    var gap:=9. if extent>0. and caption!="" else 0.
    pt=_fit(font,caption,pt,r.size.x-extent-gap-18.)
    var total:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x+extent+gap
    var p:=r.get_center()-Vector2(total*.5,0.)
    if pressed:p.y+=1.
    if extent>0.:icon(s,symbol,p+Vector2(extent*.5,0.),extent,tint)
    if caption!="":
        p+=Vector2(extent+gap,pt*.34)
        s.draw_string(font,p+Vector2(0,1.5),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,Color("fff3c863") if on else Color("000000df"))
        s.draw_string(font,p,caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,tint)

func icon(s:Control,key:String,pos:Vector2,d:float,tint:=WHITE):
    if ICONS.has(key):
        var dst:=Rect2(pos-Vector2.ONE*(d*.5),Vector2.ONE*d)
        var shade:=Color("ffeeb66b") if tint==INK else Color("000000d0")
        s.draw_texture_rect(ICONS[key],Rect2(dst.position+Vector2(0,1.7),dst.size),false,shade)
        s.draw_texture_rect(ICONS[key],dst,false,tint)
        return
    var k:=d/24.
    var w:=maxf(1.5,k*1.7)
    match key:
        "wings":
            for side in [-1,1]:
                for j in 3:
                    var start:=pos+Vector2(side*(7-j),j*3-5)*k
                    s.draw_line(start,start+Vector2(side*(9-2*j),0)*k,tint,k*2.,true)
            s.draw_circle(pos,6.*k,tint,true,-1,true)
            _star(s,pos,5.*k,Color("d79f47") if tint==INK else Color("192534"))
        "gallery":
            s.draw_rect(Rect2(pos-Vector2(10,8)*k,Vector2(20,16)*k),tint,false,w,true)
            s.draw_circle(pos+Vector2(-4,-3)*k,2*k,tint,true,-1,true)
            var triangle:=PackedVector2Array([pos+Vector2(-9,6)*k,pos+Vector2(0,-2)*k,pos+Vector2(9,6)*k])
            s.draw_colored_polygon(triangle,tint)
        "map":
            for i in 3:
                var a:=pos+Vector2(i*7-10,-9+3*(i%2))*k
                var b:=a+Vector2(6,3-6*(i%2))*k
                var h:=Vector2(0,16)*k
                s.draw_colored_polygon(PackedVector2Array([a,b,b+h,a+h]),tint.darkened(.28 if i==1 else 0.))
        "runway":
            for side in [-1,1]:
                s.draw_line(pos+Vector2(side*5,-8)*k,pos+Vector2(side*10,8)*k,tint,2.4*k,true)
            for i in 3:
                s.draw_line(pos+Vector2(0,i*6-8)*k,pos+Vector2(0,i*6-4)*k,tint,w,true)

func _star(s:Control,p:Vector2,r:float,c:Color):
    var star:=PackedVector2Array()
    for i in 10:star.append(p+Vector2.UP.rotated(i*TAU/10.)*r*(1. if i%2==0 else .44))
    s.draw_colored_polygon(star,c)

func panel(s:Control,r:Rect2,top:=Color("222c38"),bottom:=Color("0e141d")):
    var pts:=Metal.outline(r,10.)
    s.draw_polygon(pts,PackedColorArray([top,top,top,bottom,bottom,bottom,bottom,top]))
    rim(s,r)

func rim(s:Control,r:Rect2,selected:=false,mask:=false):
    var pts:=Metal.outline(r,10.)
    if mask:
        for i in 4:
            var a:=pts[2*i]
            var b:=pts[(2*i+7)%8]
            var c:=Vector2(a.x,b.y) if i%2==1 else Vector2(b.x,a.y)
            s.draw_colored_polygon(PackedVector2Array([a,b,c]),Color("0b121d"))
    pts.append(pts[0])
    if selected:
        s.draw_polyline(pts,Color("ff800634"),8.,true)
        s.draw_polyline(pts,Color("ffae3d"),3.6,true)
    s.draw_polyline(pts,Color("fff7db") if selected else Color("758593"),1.35,true)
    s.draw_line(pts[0],pts[1],Color("fff5d5") if selected else Color("dce5ef96"),1.2,true)

func fade(s:Control,r:Rect2,from:Color,to:Color,vertical:=true):
    var a:=r.position
    var b:=r.end
    s.draw_polygon(PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),
        PackedColorArray([from,from if vertical else to,to,to if vertical else from]))

func seal(s:Control,p:Vector2,d:float):
    s.draw_circle(p,d*.52,INK,true,-1,true)
    s.draw_arc(p,d*.50,0.,TAU,32,GOLD,1.9,true)
    icon(s,"check",p,d*.82,GOLD)

func medal(s:Control,p:Vector2,d:float,earned:bool):
    var c:=GOLD if earned else Color("aebac7")
    Metal.badge(s,Rect2(p-Vector2.ONE*d*.5,Vector2.ONE*d),11,Color("ffdc87") if earned else Color.WHITE)
    if earned:return
    var add:=p+Vector2(.33,.31)*d
    s.draw_circle(add,d*.16,Color("101620"),true,-1,true)
    s.draw_arc(add,d*.16,0.,TAU,24,c,1.6,true)
    for axis in [Vector2.RIGHT,Vector2.UP]:
        s.draw_line(add-axis*d*.08,add+axis*d*.08,c,2.,true)

# Match the six patches projected onto the aircraft by career/insignia.gd.
func patch(s:Control,at:Vector2,d:float,index:int):
    var k:=d/200.
    var gold:=Color("ffc86e")
    var silver:=Color("d6e5fa")
    var c:=gold if index in [0,4,5] else silver
    for side in [-1,1]:
        for i in 3:
            var a:=at+Vector2(side*(55-i*3),-10+i*11)*k
            var b:=a+Vector2(side*(44-i*11),-9)*k
            if index==5:
                a=at+Vector2(side*(52-i*7),14+i*11)*k
                b=a+Vector2(side*21,-12)*k
            s.draw_line(a,b,INK,10.*k,true)
            s.draw_line(a,b,c.darkened(.4),7.*k,true)
            s.draw_line(a-Vector2.DOWN*k,b-Vector2.DOWN*k,c,4.*k,true)
    s.draw_circle(at,56.*k,Color("0a1322"),true,-1,true)
    s.draw_arc(at,52.*k,0.,TAU,64,c,3.*k,true)
    s.draw_arc(at,48.*k,0.,TAU,64,c.darkened(.5),2.*k,true)
    if index==3:s.draw_arc(at,41.*k,0.,TAU,40,c,3.*k,true)
    var edges:int=[4,8,3,6,10,6][index]
    var points:=PackedVector2Array()
    for i in edges:
        var radius:=34. if i%2==0 or index in [0,2,3,5] else 14.
        points.append(at+Vector2.UP.rotated(i*TAU/edges)*radius*k)
    for j in edges:
        var tint:=c.darkened(.33) if j%2==0 else c
        s.draw_colored_polygon(PackedVector2Array([at,points[j],points[(j+1)%edges]]),tint)
    s.draw_circle(at,10.*k,INK,true,-1,true)
    s.draw_circle(at,5.*k,c,true,-1,true)
