extends Control
## One refresh-limited instrument atlas for the entire 3D panel.
const Types=preload("res://cockpit/types.gd")
const FONT=preload("res://fonts/NotoSansDisplay.ttf")
const Pilot=preload("res://flight/player.gd")
const BG:=Color("061016")
const EDGE:=Color("354653")
const BLUE:=Color("86cdff")
const PALE:=Color("ebfaf6")
const WHITE:=Color("e8ede7")
const AMBER:=Color("ffb747")
const RED:=Color("ff6243")
const GREEN:=Color("5af7a6")
const DIM:=Color("94a6aa")
const BRASS:=Color("c29863")
var game
var cabin
var count:=0
var ink:Color
var data:Dictionary={}

func _ready():
    mouse_filter=Control.MOUSE_FILTER_IGNORE

func _s(s:String,x:float,y:float,pt:int,c:Color=WHITE,align:=HORIZONTAL_ALIGNMENT_CENTER):
    var at:=Vector2(x,y)
    var width:=FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1.,pt).x
    if align==HORIZONTAL_ALIGNMENT_CENTER:at.x-=width*.5
    if align==HORIZONTAL_ALIGNMENT_RIGHT:at.x-=width
    draw_string(FONT,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1.,pt,c)

func _l(a:Vector2,b:Vector2,col:Color,width:=2.):
    draw_line(a,b,col,width,true)

func _rect(x:float,y:float,w:float,h:float,col:Color):
    draw_rect(Rect2(x,y,w,h),col)

func _block(x:float,y:float,w:float,h:float):
    _rect(x-4,y-4,w+8,h+8,Color("080c0f"))
    draw_rect(Rect2(x-3,y-3,w+6,h+6),EDGE,false,3,true)
    _rect(x,y,w,h,BG)

func _dial(origin:Vector2,radius:float,value:float,caption:String,reading:String,c:Color=PALE,warning:=false):
    if (cabin.offline==2 and caption=="М") or (cabin.offline==3 and caption=="КМ/Ч"):
        draw_circle(origin,radius,EDGE)
        draw_circle(origin,radius-6,BG)
        _s("ОТКАЗ",origin.x,origin.y+6,21,AMBER)
        return
    var brass:bool=cabin.type_id in Types.VINTAGE
    var shell:=BRASS if brass else EDGE
    draw_circle(origin,radius+4,Color("040608"),true,-1,true)
    draw_circle(origin,radius,shell.darkened(.4),true,-1,true)
    draw_circle(origin,radius-6,Color("141413") if brass else BG,true,-1,true)
    draw_arc(origin,radius-3,-PI*.97,-.02,36,shell,3.,true)
    draw_arc(origin,radius-13,PI*.75,PI*2.25,44,DIM,1.7,true)
    var limit:=clampf(value,0.,1.)
    draw_arc(origin,radius-13,PI*.75,PI*(.751+1.5*limit),36,RED if warning else c,5.5,true)
    for i in 21:
        var a:=Vector2.RIGHT.rotated(PI*(.75+1.50*float(i)/20.))
        _l(origin+a*(radius-11),origin+a*(radius-23 if i%5==0 else radius-16),c if i%5==0 else DIM,3 if i%5==0 else 1.5)
    var pointer:=Vector2.RIGHT.rotated(PI*(.75+1.5*limit))
    var needle:=PackedVector2Array([origin+pointer*(radius-11),origin-pointer*7.+pointer.orthogonal()*4.,origin-pointer*7.-pointer.orthogonal()*4.])
    draw_colored_polygon(needle,AMBER if not warning else RED)
    draw_circle(origin,6.,shell,true,-1,true)
    _s(caption,origin.x,origin.y+radius*.62,17,DIM)
    _rect(origin.x-radius*.49,origin.y+6,radius*.98,24,Color("0a1014"))
    _s(reading,origin.x,origin.y+26,22,RED if warning else c)

func _attitude(origin:Vector2,radius:float):
    if cabin.offline==1:
        draw_circle(origin,radius+4,EDGE)
        draw_circle(origin,radius,Color("080c0f"))
        _s("ОТКАЗ",origin.x,origin.y+7,24,AMBER)
        return
    var p=game.player
    var roll:float=p.roll
    var pitch:float=p.pitch
    var up:=Vector2.UP.rotated(-roll)
    var forward:=Vector2.RIGHT.rotated(-roll)
    var shift:=clampf(-pitch*radius*1.1,-radius,radius)
    var col:=BLUE if game.kind==2 else ink
    draw_circle(origin,radius+10,BRASS.darkened(.39) if game.kind==2 else EDGE,true,-1,true)
    draw_circle(origin,radius+6,BG,true,-1,true)
    draw_circle(origin,radius,Color("205774") if game.kind!=2 else Color("54676a"),true,-1,true)
    # Construct only the clipped semicircle to avoid drawing over neighbouring dials.
    var theta:=acos(-shift/radius)
    if theta>PI-.01:
        draw_circle(origin,radius,Color("6d432c") if game.kind!=2 else Color("775439"))
    elif theta>.01:
        var poly:=PackedVector2Array()
        for i in 41:poly.append(origin-up.rotated(lerpf(-theta,theta,i/40.))*radius)
        draw_colored_polygon(poly,Color("6d432c") if game.kind!=2 else Color("775439"))
    var middle:=origin+up*shift
    var half:=sqrt(maxf(0.,radius*radius-shift*shift))
    if half>1.:_l(middle-forward*half,middle+forward*half,PALE,2.4)
    for j in range(-8,9):
        var offset:=shift+deg_to_rad(10.*j)*radius*1.1
        if j==0 or absf(offset)>radius*.75:continue
        var mid:=origin+up*offset
        var span:=radius*(.29 if j%2==0 else .13)
        _l(mid-forward*span,mid+forward*span,Color(PALE,.78),2.)
    for j in range(-4,5):
        var d:=Vector2.UP.rotated(PI*j/12.)
        _l(origin+d*(radius+3),origin+d*(radius-9 if j%2==0 else radius-4),PALE,2.)
    draw_colored_polygon(PackedVector2Array([origin+up*(radius-8),origin+up*(radius-22)+forward*6,origin+up*(radius-22)-forward*6]),col)
    draw_polyline(PackedVector2Array([origin+Vector2(-radius*.53,0),origin+Vector2(-radius*.16,0),origin+Vector2(0,9),origin+Vector2(radius*.16,0),origin+Vector2(radius*.53,0)]),AMBER,4.,true)

func _tape(heading:float):
    var hd:=int(roundf(heading))%360
    for i in range(-6,7):
        var n:=int(floorf(heading/5.))*5+i*5
        var x:=600.+(float(n)-heading)*5.9
        if x<426 or x>774:continue
        _l(Vector2(x,46),Vector2(x,59 if n%10==0 else 53),ink,2.)
        if n%10==0:_s("%02d"%(posmod(n,360)/10),x,42,18,ink)
    _rect(551,16,98,47,Color("19322f"))
    draw_rect(Rect2(551,16,98,47),ink,false,2.)
    _s("%03d°"%hd,600,50,33,WHITE)

func _value_bar(x:float,title:String,v:float,col:Color):
    _s(title,x,68,18,col)
    var t:=clampi(roundi(v*20.),0,20)
    for i in 20:
        _rect(x-17,248-i*8.6,34,6,col if i<t else EDGE)
    _s("%d"%roundi(v*100.),x,283,24,col)

func _jets():
    var p=game.player
    var v=data
    var glass:bool=cabin.type_id in Types.GLASS
    var realfuel:float=v.fuel
    if glass:_block(20,18,1160,315)
    else:
        _block(34,22,313,302)
        _block(403,12,394,314)
        _block(853,22,313,302)
    var speed_color:=AMBER if p.stalled else ink
    var height_color:=RED if v.low else ink
    if Pilot.Fleet.rotor(cabin.type_id):
        _drift(speed_color,height_color)
    elif glass:
        _s("СКОРОСТЬ",142,72,24,DIM)
        _s("—" if cabin.offline==3 else "%03d"%v.speed,130,141,60 if v.speed>=1000 else 69,speed_color)
        _s("КМ/Ч",253,141,22,DIM)
        _s("ВЫСОТА",142,189,24,DIM)
        _s("—" if cabin.offline==2 else str(v.height),153,242,49,height_color)
        _s("М",265,242,23,DIM)
        _value_bar(329,"ТЯГА",game.throttle,ink)
        _l(Vector2(387,40),Vector2(387,291),EDGE)
        _l(Vector2(811,40),Vector2(811,291),EDGE)
    else:
        _dial(Vector2(118,124),79,v.speed_ratio,"КМ/Ч",str(v.speed),speed_color,p.stalled)
        _dial(Vector2(267,124),77,clampf(game.altitude/8000.,0.,1.),"М",str(v.height),height_color,v.low)
        if cabin.type_id in [13,14]:
            _s("КРЫЛО" if cabin.type_id==13 else "СОПЛО",119,254,19,DIM)
            _s("%d°"%v.angle,244,258,33,WHITE)
        else:
            _s("ПОТОК",100,254,19,DIM)
            _s("M %.2f"%v.mach,241,258,33,WHITE)
        _rect(62,280,257,8,EDGE)
        _rect(62,280,clampf(v.mach,0.,1.)*257,8,AMBER if v.mach>1. else ink)
    _tape(v.heading)
    _attitude(Vector2(600,186),103)
    var ball:=clampf(v.slip,-1.,1.)*47.
    _l(Vector2(535,310),Vector2(665,310),DIM,2.)
    _l(Vector2(584,304),Vector2(584,316),WHITE,2.)
    _l(Vector2(616,304),Vector2(616,316),WHITE,2.)
    draw_circle(Vector2(600+ball,310),6,AMBER,true,-1,true)
    _s("%+.1f"%cabin.load_factor,449,147,22,AMBER if absf(cabin.load_factor)>4. else WHITE)
    _s("G",449,173,19,DIM)
    _s("%+d"%v.climb,748,147,22,ink)
    _s("М/С",748,173,18,DIM)
    _s(Types.PANEL[cabin.type_id],976,55,18,ink)
    if cabin.type_id in Types.TWIN:
        for i in 2:
            var output:float=v.output[i]
            var x:=918+102*i
            var col:=RED if v.stopped&(1<<i) else ink
            _s("ЛЕВ" if i==0 else "ПР",x,91,16,DIM)
            draw_arc(Vector2(x,150),41.,-PI*1.1,.1*PI,26,EDGE,6.,true)
            draw_arc(Vector2(x,150),41.,-PI*1.1,PI*(1.2*output-1.099),26,col,6.,true)
            _s("%d"%roundi(output*100.),x,158,28,col)
    else:
        _dial(Vector2(967,135),68,p.engine,"ДВИГ","%d%%"%roundi(p.engine*100.),ink)
    if v.remaining>=0:
        _s("РЕЗ.  %02d:%02d"%[mini(v.remaining/60,99),v.remaining%60],962,202,18,AMBER if v.leaking else DIM)
    _value_bar(1114,"ТОПЛ",realfuel,AMBER if realfuel<.20 else ink)
    _s(v.status,962,239,23,v.alert)
    if cabin.running or cabin.chrono>0.:
        _s(cabin.elapsed(cabin.chrono),962,282,29,AMBER)
        if cabin.lap>=0.:_s("L  "+cabin.elapsed(cabin.lap),962,308,20,ink)
    else:
        _s("%02d:%02d"%[int(game.clock/60.)%100,int(game.clock)%60],962,285,32,WHITE)
    _locks(450.,250.)
    for k in 2:
        var x:=743
        var col:=AMBER if v.angles.x!=v.angles.y else GREEN if v.angles[k]>0 else DIM
        if not Pilot.Fleet.rotor(cabin.type_id):
            _s(("Л " if k==0 else "П ")+str(v.angles[k])+"°",x,240+k*29,18,col)

func _vintage():
    var p=game.player
    var v=data
    var dial:=ink
    for x in [142,1058]:
        for y in [45,132,219,306]:
            _l(Vector2(x-36,y),Vector2(x+36,y),BRASS.darkened(.5),3.)
    _dial(Vector2(245,174),94,v.speed_ratio,"КМ/Ч",str(v.speed),dial,p.stalled)
    if cabin.type_id in Types.TWIN:
        _dial(Vector2(414,100),79,v.output.x,"ЛЕВ.","%d%%"%roundi(v.output.x*100.),dial,v.stopped&1!=0)
    else:
        _dial(Vector2(414,100),79,p.engine,"ОБ.","%d%%"%roundi(p.engine*100.),dial)
    _dial(Vector2(414,261),74,v.heading/360.,"КУРС","%03d"%roundi(v.heading),dial)
    _attitude(Vector2(600,184),101)
    if cabin.type_id in Types.TWIN:
        _dial(Vector2(786,100),79,v.output.y,"ПР.","%d%%"%roundi(v.output.y*100.),dial,v.stopped&2!=0)
        _value_bar(89,"БАК",v.fuel,AMBER if v.fuel<.20 else ink)
        _locks(1117.,197.)
    else:
        _dial(Vector2(786,100),79,v.fuel,"БАК","%d%%"%roundi(v.fuel*100.),dial,v.fuel<.2)
    _dial(Vector2(786,261),74,.5+p.velocity.y/120.,"М/С","%+d"%v.climb,dial)
    _dial(Vector2(955,174),94,clampf(game.altitude/8000.,0.,1.),"М",str(v.height),dial,v.low)
    _s(v.status,600,329,18,v.alert)
    if cabin.running or cabin.chrono>0.:_s(cabin.elapsed(cabin.chrono),600,32,26,AMBER)
    else:_s(Types.PANEL[cabin.type_id],600,35,23,dial)
    if v.remaining>=0:_s("%02d:%02d"%[mini(v.remaining/60,99),v.remaining%60],600,63,18,RED if v.leaking else DIM)

func _locks(x:float,y:float):
    var lo:Color=AMBER if game.player.gear>.02 else EDGE
    _s("ШАССИ",x,y-24,16,DIM)
    for k in 3:
        var c:=Vector2(x+(k-1.5)*32. if k else x,y+20. if k else y)
        draw_circle(c,7.,GREEN if data.locks&(1<<k) else lo,true,-1,true)

func _drift(speed_color:Color,height_color:Color):
    var p=game.player
    var m:Vector3=p.basis.inverse()*p.velocity
    var offset:=Vector2(m.x,m.z)*5.
    var origin:=Vector2(184.,164.)
    for r in [38.,77.]:draw_circle(origin,r,EDGE,false,2.,true)
    _l(origin-Vector2(94.,0.),origin+Vector2(94.,0.),EDGE)
    _l(origin-Vector2(0.,92.),origin+Vector2(0.,92.),EDGE)
    var end:=origin+offset.limit_length(77.)
    _l(origin,end,ink,3.7)
    draw_circle(end,6.,ink)
    _s("ВИСЕНИЕ" if p.rotor.hold else "СНОС",182,61,23,ink)
    _s("ШАГ  %d%%"%roundi(p.rotor._lift*100.),186,298,23,PALE)
    _s("—" if cabin.offline==3 else "%d"%data.speed,74,114,27,speed_color)
    _s("КМ/Ч",74,139,15,DIM)
    _s("—" if cabin.offline==2 else "%d"%data.height,298,114,25,height_color)
    _s("М",298,139,15,DIM)

func refresh():
    var p=game.player
    ink=Color(Types.INK[cabin.type_id])
    var speed:float=p.instrument_speed()*3.6
    var top_kmh:float=Pilot.Fleet.TOP_KMH[p.airframe] if p.airframe>=0 else Pilot.PROFILES[game.kind].top_kmh
    var climb:float=p.velocity.y
    var low:bool=p.airborne and p.velocity.y< -4. and game.altitude<100.
    var lateral:float=p.velocity.normalized().dot(p.basis.x)
    var f:float=game.dynamics.fuel if game.get("dynamics")!=null else 1.
    var mach:float=game.dynamics.mach if game.get("dynamics")!=null else p.speed/340.
    var status:="ПИЛОТАЖ" if p.acro else "СТАБ." if p.stability_assist else "РУЧНОЙ"
    var alert:=ink
    if not p.airborne:status="РУЛЕНИЕ" if game.phase=="taxi" else "ПОЛОСА"
    if f<.16:
        status="ТОПЛИВО"
        alert=AMBER
    if game.get("dynamics")!=null and game.dynamics.get("refueling"):
        status="ЗАПРАВКА"
        alert=GREEN
    if p.stalled or low:
        status="ВЫСОТА" if low else "СРЫВ"
        alert=RED
    data={"speed":roundi(speed),"height":roundi(maxf(0.,game.altitude)),"climb":roundi(climb),"heading":fposmod(rad_to_deg(p.heading),360.),"speed_ratio":clampf(speed/top_kmh,0.,1.),"low":low,"mach":mach,"fuel":f,"slip":lateral*4.,"status":status,"alert":alert}
    var ops=game.sortie.live if game.get("sortie") else null
    data.remaining=-1
    data.leaking=false
    data.locks=7 if p.gear>.99 else 0
    data.angles=Vector2i.ONE*roundi(p.flap*30.)
    data.stopped=0
    data.step=3
    data.dead=false
    data.output=Vector2.ONE*p.engine
    data.angle=0
    if ops:
        var sys=ops.health
        data.step=ops.crew.step
        data.dead=sys._jammed
        data.stopped=sys._motor_out
        data.locks=sys.locks
        data.angles=Vector2i(sys.degrees(0),sys.degrees(1))
        data.leaking=sys.leak>0.
        data.remaining=sys.fuel_time()
        if cabin.type_id in Types.TWIN:
            var a:float=smoothstep(0.,78.,game.condition.integrity[4])
            var b:float=smoothstep(0.,78.,game.condition.integrity[5])
            data.output=(Vector2(a,b)*p.engine*2./maxf(.001,a+b)).clamp(Vector2.ZERO,Vector2.ONE)
        if cabin.type_id==13:data.angle=roundi(20.+48.*ops.rig.model.sweep)
        if cabin.type_id==14:data.angle=roundi(90.*ops.rig.vector_power)
        if data.step<3:data.status=["","ПИТАНИЕ","ПУСК"][data.step]
    count+=1
    queue_redraw()

func _draw():
    if data.is_empty() or not is_instance_valid(game) or not is_instance_valid(game.player):return
    draw_set_transform(Vector2.ZERO,0.,size/Vector2(1200.,348.))
    _rect(0,0,1200,348,Color(Types.FACE[cabin.type_id]).darkened(.59))
    if cabin.type_id in Types.VINTAGE:_vintage()
    elif data.step==0 or data.dead:
        _rect(20,18,1160,315,Color("030608"))
        if data.step>0:_s("РЕЗЕРВНОЕ ПИТАНИЕ",600,176,27,AMBER)
    else:_jets()
