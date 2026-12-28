extends RefCounted
## Отрисовка OSD обеих камер в координатах Controls. Войска и рамки целей
## не влияют на масштаб и положение органов управления.
const FACE=preload("res://assets/fonts/LiberationSerif-Bold.ttf")
const REG=preload("res://assets/fonts/LiberationSerif-Regular.ttf")
const GREEN=Color("50e754")
const WHITE=Color("fafbfb")
const GREY=Color("999da1")
const SHADOW=Color("050706ef")
const PATTERNS={
 "0":"0e11131519110e","1":"040c040404040e","2":"0e11010204081f",
 "3":"1e01010e01011e","4":"02060a121f0202","5":"1f10101e01011e",
 "6":"0608101e11110e","7":"1f010204080808","8":"0e11110e11110e",
 "9":"0e11110f01020c",":":"00040400040400",".":"00000000000606",
 "-":"0000001f000000",">":"00100804081000","<":"00010204020100",
 "A":"0e11111f111111","C":"0f10101010100f","R":"1e11111e141211",
 "O":"0e11111111110e","V":"111111110a0a04","H":"1111111f111111",
 "m":"00001a15151515","h":"10101e11111111","k":"10101214181412",
 "/":"01010204081010","o":"00000e110e0000","*":"00000e11110e00",
 "s":"00000f100e011e"," ":"00000000000000"
}
var atlas:ImageTexture
var glyphs:={}
var inset:=0.
var bottom:=0.
var last_layout:=Vector2.ZERO
var screen:=Vector2.ZERO
var readouts:={}
var exclusion:Array[Rect2]=[]

var kvn_style:=false
var vampire:=preload("res://vampire_osd.gd").new()

# Земная вертикаль в осях корпуса. При крене вправо горизонт поднимается
# вправо. При подъёме носа линия уходит вниз. Угол установки камеры
# не меняет нулевую отметку, за неё отвечает горизонтальный корпус.
var horizon_axis:=Vector2.RIGHT
var horizon:=PackedVector2Array()

func attitude(body:Basis,center:Vector2,reach:float):
 var up:=body.transposed()*Vector3.UP
 var tangent:=Vector2(up.y,up.x)
 if tangent.length_squared()>.00001:horizon_axis=tangent.normalized()
 var down:=Vector2(-horizon_axis.y,horizon_axis.x)
 var shift:=-asin(clampf(up.z,-1.,1.))*reach*.43
 var origin:=center+down*shift
 var step:=reach/6.62
 horizon.clear()
 for side in [-1,1]:
  for n in 6:
   var along:Vector2=horizon_axis*side*step
   horizon.append(origin+along*(1.+n))
   horizon.append(origin+along*(1.60+n))

func horizon_osd(ui,center:Vector2):
 var body:Basis=ui.game.quad.get_global_transform_interpolated().basis
 var reach:=minf(center.y*.54,center.x*.292)
 attitude(body,center,reach)
 var visible_segments:=PackedVector2Array()
 for i in range(0,horizon.size(),2):
  var a:=horizon[i]
  var b:=horizon[i+1]
  var area:=Rect2(a,b-a).abs().grow(4.)
  var clear_line:=true
  for r:Rect2 in readouts.values():
   if r.intersects(area):
    clear_line=false
    break
  if clear_line:
   visible_segments.append(a)
   visible_segments.append(b)
 if not visible_segments.is_empty():
  ui.draw_multiline(visible_segments,Color("07100edb"),5.8,true)
  ui.draw_multiline(visible_segments,WHITE,2.7,true)

func _init():
 # Собственный растровый шрифт 5 × 7. Белый штрих с контуром в одном атласе.
 var img:=Image.create(PATTERNS.size()*21,27,false,Image.FORMAT_RGBA8)
 var x:=0
 for key in PATTERNS:
  var pattern:String=PATTERNS[key]
  glyphs[key]=Rect2(x,0,21,27)
  for outline in [true,false]:
   var d:=2 if outline else 0
   for y in 7:
    var row:=pattern.substr(y*2,2).hex_to_int()
    for col in 5:
     if row & (16>>col):
      img.fill_rect(Rect2i(x+3+3*col-d,3+3*y-d,3+2*d,3+2*d),SHADOW if outline else WHITE)
  x+=21
 atlas=ImageTexture.create_from_image(img)

func adapt(ui):
 var vp:=Vector2(ui.w,ui.h)
 var win:=Vector2(DisplayServer.window_get_size())
 if vp==last_layout and win==screen:return
 last_layout=vp
 screen=win
 inset=0.
 bottom=0.
 if OS.has_feature("mobile") and win.x>0. and win.y>0.:
  var area:=DisplayServer.get_display_safe_area()
  if area.size.x>0 and area.size.y>0:
   inset=clampf(maxf(area.position.x,win.x-area.end.x)*vp.x/win.x,0.,96.)
   bottom=clampf((win.y-area.end.y)*vp.y/win.y,0.,70.)

func serif(ui,s:String,x:float,y:float,pt:int,c:=WHITE,align:=0,font:Font=FACE):
 var width:=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
 var p:=Vector2(roundf(x-align*width*.5),roundf(y))
 ui.draw_string_outline(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,4,SHADOW)
 ui.draw_string(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,c)
 readouts[s]=Rect2(p.x-2,p.y-pt,width+4,pt+6)

func pix(ui,s:String,x:float,y:float,sz:=1.,align:=0,spacing:=21.):
 var width:=((s.length()-1)*spacing+21.)*sz
 var origin:=Vector2(roundf(x-align*width*.5),roundf(y-13.5*sz))
 for k in s.length():
  var src:Rect2=glyphs.get(s[k],glyphs[" "])
  var r:=Rect2(origin+Vector2(roundf(k*spacing*sz),0),Vector2(21.,27.)*sz)
  ui.draw_texture_rect_region(atlas,r,src)
 if s.length()>1:readouts[s]=Rect2(origin,Vector2(width,27*sz))

func keycap(ui,key:String,r:Rect2,title:String,size:int):
 ui.buttons[key]=r
 exclusion.append(r)
 var pressed:bool=key in ui.fingers.values()
 var fill:=Color("0d1416b5") if not pressed else Color("374244d8")
 if key=="arm" and not ui.game.armed:fill=Color("812f28c7")
 ui.draw_rect(r,fill)
 ui.label(title,r.get_center().x,r.get_center().y+size*.33,size,WHITE,REG,1)

func stick(ui,p:Vector2,v:Vector2,gas:bool):
 var opacity:float=ui.game.settings.opacity
 var r:float=ui.radius+19.
 var rect:=Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2.)
 exclusion.append(rect)
 ui.draw_rect(rect,Color(.30,.325,.365,.78*opacity))
 ui.draw_rect(rect,Color(1.,1.,1.,opacity*.75),false,1.7)
 for axis in [Vector2.RIGHT,Vector2.DOWN]:
  ui.line(p-axis*r,p+axis*r,Color(1.,1.,1.,.34*opacity),1.25)
 if gas:v.y=2.*v.y-1.
 var knob:Vector2=p+Vector2(v.x,-v.y)*ui.radius
 ui.draw_circle(knob,clampf(r*.31,29.,43.),Color(1.,1.,1.,minf(1.,opacity*1.09)),true,-1,true)
 if gas:
  var bw:=minf(r*.89,117.)
  var y:=p.y-r-79.
  keycap(ui,"arm",Rect2(p.x-bw-4,y,bw,54),"ARM" if ui.game.armed else "ARM · OFF",18)
  keycap(ui,"restart",Rect2(p.x+4,y,bw,54),"К бойцу" if ui.game.foot_active else "Новый",18)
 else:
  if ui.game.heavy:
   if ui.game.settings.vampire_osd and vampire.panel_top:return
   keycap(ui,"hover",Rect2(p.x-89,p.y-r-100,178,82),"В Acro" if ui.game.lift.held and not ui.game.lift.flying else "Зависнуть",22)
  else:keycap(ui,"acro",Rect2(p.x-77,p.y-r-100,154,82),"Acro",25)

func signal_icon(ui,p:Vector2,level:float,link:bool):
 for pass_id in 2:
  var color:=SHADOW if pass_id==0 else WHITE
  var thick:=6.3 if pass_id==0 else 2.4
  if link:
   ui.line(p+Vector2(2,0),p+Vector2(2,-18),color,thick)
   for i in [1,2]:
    ui.draw_arc(p+Vector2(2,-18),i*5.2,-.92,.92,9,color,thick,true)
  for i in 4:
   var b:=p+Vector2(8+i*5 if link else 3+i*5,2)
   if pass_id==0 or level>i*.245:ui.line(b,b-Vector2(0,3.+i*(3. if link else 5.)),color,thick)

func battery_icon(ui,p:Vector2,level:float):
 ui.draw_rect(Rect2(p.x-1,p.y-9,28,18),SHADOW)
 ui.draw_rect(Rect2(p.x+26,p.y-5,5,10),SHADOW)
 ui.draw_rect(Rect2(p.x+1,p.y-7,24,14),WHITE,false,2)
 ui.draw_rect(Rect2(p.x+26,p.y-3,3,6),WHITE)
 ui.draw_rect(Rect2(p.x+5,p.y-3,roundf(16.*level),6),Color.ORANGE_RED if level<.14 else WHITE)

func draw(ui):
 var g=ui.game
 var height:float=ui.h-bottom
 var cx:float=ui.w*.5
 var cy:float=ui.h*.5
 var now:=int(g.flight_seconds)
 var time:="%02d:%02d"%[now/60,now%60]
 var hz:=Engine.get_frames_per_second()
 var edge:=maxf(14.,inset+6.)
 var lx:float=ui.left_center.x+ui.radius+19.+22.
 var rx:float=ui.w-lx
 var base:=height-40.
 readouts.clear()
 horizon.clear()
 exclusion.clear()
 kvn_style=g.kvn
 if g.heavy and g.lift.map_visible:
  if g.mode=="flight":g.lift.draw_map(ui)
  return
 var instruments:bool=g.heavy and g.settings.vampire_osd
 if instruments:vampire.draw(ui)
 else:vampire.cards.clear()
 stick(ui,ui.left_center,ui.left,true)
 stick(ui,ui.right_center,ui.right,false)
 if not instruments:
  keycap(ui,"pause",Rect2(ui.w-maxf(32.,edge)-116.,31.,116.,54.),"Пауза",18)
  if g.heavy:keycap(ui,"hud_switch",Rect2(ui.w-maxf(32.,edge)-209.,31.,84.,54.),"OSD",18)
  if g.settings.counter:serif(ui,"%d FPS"%hz,edge,20,16)
 if g.heavy:
  g.lift.draw(ui)
 elif not g.kvn:
  signal_icon(ui,Vector2(edge+17,56),g.signal_level,true)
  pix(ui,"2:%03d"%g.lq,edge+52,46,1.06,0,24.)
  var x:float=ui.buttons.pause.position.x-20.
  signal_icon(ui,Vector2(x-122.,55),g.signal_level,false)
  pix(ui,str(g.rssi),x,46,1.0,2,23.)
  var gauge_x:float=maxf(ui.w*.252,lx-1.)
  for sign_x in [-1,1]:
   var side:float=gauge_x if sign_x==-1 else ui.w-gauge_x
   for i in range(-6,7):
    var at_y:=cy+i*25.6
    if abs(i)%2==0:
     ui.draw_circle(Vector2(side,at_y),5.25,SHADOW,true,-1,true)
     ui.draw_circle(Vector2(side,at_y),2.65,WHITE,true,-1,true)
    else:
     ui.line(Vector2(side-5,at_y),Vector2(side+5,at_y),SHADOW,6.)
     ui.line(Vector2(side-4,at_y),Vector2(side+4,at_y),WHITE,2.1)
   pix(ui,">" if sign_x==-1 else "<",side-sign_x*23,cy,.93,1)
  pix(ui,"-o-",cx,cy,.90,1,25.)
  pix(ui,"ACRO",cx,height-42.,1.02,1,29.)
  # Показатели находятся рядом с границами квадратов, за пределами зон касания.
  pix(ui,"%dmAh"%roundi(g.mah),lx,base-40,.87)
  battery_icon(ui,Vector2(lx,base),g.battery)
  pix(ui,"%.1fV"%g.voltage,lx+35,base,.96)
  pix(ui,time,rx,base-40,.87,2)
  pix(ui,"%dkm/h"%roundi(g.ground_speed*3.6),rx,base,.88,2)
 else:
  serif(ui,"ACRO",edge,43,21,GREEN)
  serif(ui,time,edge,79,22)
  serif(ui,"%.1f alt m"%maxf(0.,g.quad.position.y-g.course.ground_y(g.quad.position)-.061),edge,121,22)
  serif(ui,"%.1fV"%g.voltage,cx-82.,48,23,WHITE,1)
  serif(ui,"%.1fV"%(g.voltage/6.),cx+80.,48,23,WHITE,1)
  serif(ui,"pitch: %.1f"%g.pitch_angle,cx,88,22,WHITE,1)
  var center:=Vector2(cx,cy)
  for d in [Vector2.RIGHT,Vector2.DOWN]:
   ui.line(center-10*d,center+10*d,Color("3b3010a0"),4.6)
   ui.line(center-10*d,center+10*d,Color("ffea12"),2.8)
  var state:="on" if g.link_on else "off"
  var y0:=height-248.
  var inc:=40.
  var lcol:=["link: "+state,"RXg: "+state,"TXg: "+state,"FW: 2.27.3"]
  var rcol:=["%.0f m"%g.quad.position.distance_to(g.home),"%.0f mAh"%g.mah,"%.1f A"%g.current_amps,"газ: %d %%"%roundi(g.quad.throttle*100.),"SN: 618792885"]
  for n in lcol.size():serif(ui,lcol[n],lx,y0+n*inc,21)
  serif(ui,"Нить: %.0f м"%maxf(0,g.SPOOL_LENGTH-g.distance_flown),lx,y0+4*inc,19,WHITE)
  for n in rcol.size():serif(ui,rcol[n],rx,y0+n*inc,21,WHITE,2)
  if g.settings.counter:serif(ui,"FPS: %d"%hz,cx,height-58.,22,WHITE,1)
  var labels:=["БПЛА","Пульт","НСУ","Запись","Вкл. тепл.","Станд.","Тепл. Загр."]
  var offset:=edge
  var gap:=clampf((ui.w-2*edge)*.034,24.,58.)
  for i in labels.size():
   serif(ui,labels[i],offset,height-10.,18,GREEN if i!=6 else GREY)
   offset+=FACE.get_string_size(labels[i],HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+gap
 if g.kvn:
  if g.workshop.thermal:
   var label:="Тепло 4K" if g.workshop.thermal==7 else "Тепло"
   ui.button("thermal",Rect2(cx-220.,height-154.,139.,61.),"Цвет" if g.heat_on else label,g.heat_on,20)
  if g.workshop.legs:
   var land:bool=g.quad.position.y-g.course.ground_y(g.quad.position)<=3. and g.quad.linear_velocity.length()<=4.
   ui.button("park",Rect2(cx+81.,height-154.,139.,61.),"Взлететь" if g.parked else ("Посадка" if land else "≤ 3 м"),g.parked or land,20)
 if not g.armed and not g.parked:
  serif(ui,"DISARMED",cx,cy+63,24,Color("ffba69"),1)
 if g.mission==g.SEARCH:
  var sc=g.scouts
  var status:="Найдено  %d / %d     •     Поражено  %d"%[sc.found,sc.total,sc.eliminated]
  if sc.found==sc.total:status+="     •     Итоги в паузе"
  else:
   var delta:Vector3=g.village.entrance-g.quad.position
   delta.y=0.
   if delta.length()>120. and g.quad.position.z>25.:
    status+="     •     До въезда  %d м"%roundi(delta.length())
  serif(ui,status,cx,129.,20,WHITE,1)
  if sc.progress>0.:ui.draw_arc(Vector2(cx,cy),34.,-PI/2.,TAU*sc.progress-PI/2.,40,GREEN,3.,true)
  if sc.danger>.02:
   ui.draw_rect(Rect2(0,0,ui.w,ui.h),Color(.97,.22,.11,.80*sc.danger),false,14.)
   serif(ui,"ОГОНЬ",cx,171,20,Color("ff9c5e"),1)
 elif g.settings.markers:
  ui.mark_vehicles()
  if g.mission<0:serif(ui,"Счёт  %d   /   Рекорд  %d"%[g.destroyed,g.record],cx,124,19,WHITE,1)
 if g.mission>=0 and g.flight_seconds>=90.:
  serif(ui,"Осталось  %d с"%(120-now),cx,124,20,Color("ffb859") if now>=110 else WHITE,1)
 if g.kvn:horizon_osd(ui,Vector2(cx,cy))
