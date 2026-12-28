extends RefCounted
## Helicopter-specific instruments use the existing HUD layout rectangles.
const Rotor=preload("res://fleet/controls/rotor.gd")
const GREEN:=Color("8ce6c2")
const BLUE:=Color("8dd8f6")
const SHADE:=Color("101c28")
const VS:=11
const MOTION:=12
const SECTIONS:=["Корпус","Левый борт","Правый борт","Хвост","Двигатель Л","Двигатель П","Шасси"]

static func accent(h)->Color:
    return GREEN if h._rotor_display() and h.game.vehicle_id()==3 else BLUE

static func hover_button(h,rect:Rect2,preview:bool):
    var held:bool=not preview and h.game.player.rotor.hold
    var c:=rect.get_center()
    var tone:Color=accent(h) if held else h.DIM
    var opacity:float=h._fade
    h._fade*=h._alpha("acro")
    h._plate(rect,tone if held else h.EDGE,held)
    var o:=c-Vector2(rect.size.x*.34,0.)
    var ink:Color=h._ink(tone)
    for d in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
        h.draw_line(o+d*7.,o+d*13.,ink,1.8,true)
    h.draw_circle(o,9.,ink,false,1.7,true)
    h.draw_circle(o,3.,ink,true,-1.,true)
    h._text("ВИСЕНИЕ",c+Vector2(12.,0.),16 if rect.size.x<150 else 18,tone)
    h._fade=opacity

static func presets(h,preview:bool):
    var opacity:float=h._fade
    var setting:float=0. if preview else h.game.throttle
    for key in ["gear","flap"]:
        h._fade=opacity*h._alpha(key)
        var r:Rect2=h._buttons[key]
        var up:bool=key=="gear"
        var value:=Rotor.CLIMB if up else Rotor.DESCEND
        var selected:=is_equal_approx(value,setting)
        var shade:Color=accent(h) if up else h.GOLD
        h._plate(r,shade if selected else h.EDGE,selected)
        var symbol:=r.get_center()-Vector2(r.size.x*.34,0)
        var side:=1. if up else -1.
        for n in [-1,1]:
            var a:=symbol+Vector2(0,side*(n*5.-3.))
            h.draw_polyline(PackedVector2Array([a+Vector2(-9,side*7.),a,a+Vector2(9,side*7.)]),h._ink(shade),2.6,true)
        var center:=r.get_center()+Vector2(16,0)
        h._text("НАБОР" if up else "СНИЖЕНИЕ",center-Vector2(0,10),15 if r.size.x<151 else 17,h.WHITE)
        h._text("%d%%"%roundi(100.*value),center+Vector2(0,10),15,shade)
    h._fade=opacity

static func vertical(h,center:Vector2,step:float):
    var rate:float=h.game.player.velocity.y
    var moving:=absf(rate)>.12
    var shade:Color=accent(h) if rate>=-.12 else h.HOT if rate< -6. else h.GOLD
    var c:=center-Vector2(step*.34,0.)
    h.draw_line(c-Vector2(0,15),c+Vector2(0,15),h.EDGE,2.)
    h.draw_line(c-Vector2(6,0),c+Vector2(6,0),h.EDGE,1.8)
    var extent:=clampf(rate*1.35,-15.,15.)
    h.draw_line(c,c-Vector2(0,extent),shade,3.)
    h.draw_circle(c-Vector2(0,extent),3.,shade,true,-1.,true)
    var speed:=("%+d"%roundi(rate) if absf(rate)>=99.95 else "%+.1f"%rate) if moving else "0.0"
    h._text(speed,center+Vector2(9.,-9.),16 if step<95 else 18,shade)
    h._text("м/с",center+Vector2(9.,10.),14,h.DIM)

static func drift(h,center:Vector2,step:float):
    var p=h.game.player
    var v:Vector3=Basis(Vector3.UP,p.heading)*p.velocity
    var path:=Vector2(v.x,v.z)
    var phase:="ВИСЕНИЕ" if path.length()<.55 else ("ВПЕРЁД" if v.z<0. else "НАЗАД")
    if absf(v.x)>maxf(.55,absf(v.z)):phase="ВПРАВО" if v.x>0. else "ВЛЕВО"
    if not p.airborne:phase="ЗЕМЛЯ"
    elif path.length()<.55 and absf(v.y)>.15:phase="НАБОР" if v.y>0. else "СНИЖЕНИЕ"
    var shade:Color=accent(h)
    var center_dot:=center-Vector2(step*.323,0)
    h.draw_circle(center_dot,14.,h.EDGE,false,1.4,true)
    h.draw_line(center_dot-Vector2(0,17),center_dot-Vector2(0,10),h.DIM,1.7)
    var tip:=center_dot+path.limit_length(12.)
    h.draw_line(center_dot,tip,shade,1.8,true)
    h.draw_circle(tip,3.8,shade,true,-1.,true)
    h._text(h.game.vehicle_name(),center+Vector2(15,-9),16,h.WHITE)
    h._text(phase,center+Vector2(15,10),13,shade)

static func status(h,r:Rect2,preview:=false):
    var alpha:float=h._alpha("status")
    var state=h.game.condition
    var center:=r.get_center()
    var unit:=minf(r.size.x/105.,r.size.y/135.)
    h.draw_set_transform(center,0.,Vector2.ONE*unit)
    var edge:=Color(SHADE,alpha)
    var body:=Color(state.tint(0),alpha)
    var aft:=Color(state.tint(3),alpha)
    var pivot:=Vector2(0.,-13.)
    h.draw_circle(pivot,48.,Color("101c286a"),true,-1.,true)
    h.draw_circle(pivot,48.,Color(h.DIM,alpha*.67),false,1.2,true)
    h.draw_line(Vector2(0.,5.),Vector2(0,56.),edge,9.,true)
    h.draw_line(Vector2(0.,5.),Vector2(0,56.),aft,5.,true)
    h.draw_line(Vector2(-14.,48.),Vector2(14.,48.),edge,7.,true)
    h.draw_line(Vector2(-14.,48.),Vector2(14.,48.),aft,4.,true)
    for sign_ in [-1.,1.]:
        var wing:=Vector2(sign_*23.,-6.)
        h.draw_line(pivot,wing,edge,10.,true)
        h.draw_line(pivot,wing,Color(state.tint(1 if sign_<0. else 2),alpha),7.,true)
        h.draw_rect(Rect2(sign_*13.-5.,-20.,10.,27.),edge)
        h.draw_rect(Rect2(sign_*13.-3.7,-18.5,7.4,24.),Color(state.tint(4 if sign_<0. else 5),alpha))
    h.draw_line(Vector2(0.,-39.),Vector2(0.,13.),edge,19.,true)
    h.draw_line(Vector2(0.,-39.),Vector2(0.,13.),body,16.,true)
    h.draw_circle(Vector2(0.,-39.),8.,body,true,-1.,true)
    h.draw_circle(Vector2(0.,14.),8.,body,true,-1.,true)
    h.draw_rect(Rect2(-5.5,-39.,11.,14.),edge)
    h.draw_line(Vector2(-4.,-33.),Vector2(4.,-33.),body,1.3)
    var blades:=4 if h.game.vehicle_id()==3 else 5
    for blade in blades:
        var dir:=Vector2.from_angle(.6+TAU*blade/blades)
        h.draw_line(pivot,pivot+dir*45.,edge,5.6,true)
        h.draw_line(pivot,pivot+dir*45.,Color(state.tint(0),alpha*.85),3.,true)
        h.draw_line(pivot+dir*39.,pivot+dir*45.,Color(accent(h),alpha),3.,true)
    h.draw_circle(pivot,5.,edge,true,-1.,true)
    h.draw_circle(pivot,3.,Color(accent(h),alpha),true,-1.,true)
    var contact:=Color(state.tint(6) if state.integrity[6]<80. else GREEN,alpha)
    for x in [-12.,12.]:h.draw_circle(Vector2(x,7.),2.3,contact,true,-1.,true)
    h.draw_set_transform(Vector2.ZERO)
    if preview or state.expanded<=0.:return
    var zone:Rect2=h._area
    var left:=center.x+r.size.x*.55
    if left+202.>zone.end.x:left=center.x-r.size.x*.55-202.
    var top:=clampf(center.y-108.,zone.position.y,zone.end.y-216.)
    h._plate(Rect2(left,top,202.,216.))
    for j in SECTIONS.size():
        var line:=top+20.+j*29.
        h._text(SECTIONS[j],Vector2(left+72.,line),15,h.WHITE)
        h._text("%d%%"%int(state.integrity[j]),Vector2(left+164.,line),15,state.tint(j))

static func mode_button(h,preview:bool):
    var m:bool=not preview and h.game.player.rotor.manual
    var rect:Rect2=h._buttons.manual
    var opacity:float=h._fade
    h._fade*=h._alpha("manual")
    var c:=rect.get_center()
    var tone:Color=h.GOLD if m else accent(h)
    h._plate(rect,tone,m)
    var center:=Vector2(rect.position.x+24.,c.y)
    var ink:Color=h._ink(tone)
    var axis:=Vector2.RIGHT.rotated(-.43 if m else 0.)
    h.draw_arc(center,11.,.4,PI-.4,18,ink,1.8,true)
    h.draw_arc(center,11.,PI+.4,TAU-.4,18,ink,1.8,true)
    h.draw_line(center-axis*13.,center+axis*13.,ink,1.9,true)
    h._text("РУЧНОЙ" if m else "СТАБИЛИЗАЦИЯ",c+Vector2(12.,0.),16 if rect.size.x>=180. else 13,tone)
    h._fade=opacity
