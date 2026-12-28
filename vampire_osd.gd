extends RefCounted
## Раскладка по снимку дисплея в Focus. Значения из игровой сцены, без
## подключения к оборудованию. Мелкие подписи на фото неразборчивы.
const LIGHT:=Color("fcfcfaf1")
const INK:=Color("172732")
const FAINT:=Color("52626b")
const LINE:=Color("b3c2c7")
const GREEN:=Color("12704f")
const CORAL:=Color("bb4439")
const GOLD:=Color("ffcc55")
const SKY:=Color("4178aa")
const LAND:=Color("946244")
const SHADOW:=Color("09142255")
var cards:Array[Rect2]=[]
var heading:=0.
var home_distance:=0.
var altitude:=0.
var panel_top:=false

func _plate(u,r:Rect2,radius:int=5):
 cards.append(r)
 u.panel(Rect2(r.position+Vector2(0,3),r.size),SHADOW,radius)
 u.panel(r,LIGHT,radius,Color("ffffff90"))

func _disk(u,p:Vector2,r:float,c:Color):
 u.draw_circle(p,r,c,true,-1,true)

func _key(u,key:String,r:Rect2,label:String,on:bool):
 u.buttons[key]=r
 u.hud.exclusion.append(r)
 var pressed:bool=key in u.fingers.values()
 var fill:=Color("dbe6e7") if not on else Color("19474c")
 u.panel(r,Color("93babc") if pressed else fill,5)
 u.label(label,r.get_center().x,r.get_center().y+7,19,Color.WHITE if on else INK,u.B,1)

func _watch(u,p:Vector2):
 u.circle(p,10.,FAINT,2.2)
 u.line(p,p+Vector2(0,-6),FAINT)
 u.line(p,p+Vector2(5,2),FAINT)

func _dish(u,p:Vector2):
 u.draw_arc(p,11.,-.1,PI*.5+.1,16,GREEN,2.6,true)
 u.line(p+Vector2(-1,11),p+Vector2(11,-1),GREEN,2.3)
 u.line(p+Vector2(5,5),p+Vector2(-2,-2),GREEN)
 u.line(p+Vector2(6,9),p+Vector2(10,14),GREEN)
 u.line(p+Vector2(0,14),p+Vector2(15,14),GREEN)
 for i in [6.,11.]:u.draw_arc(p-Vector2(1,1),i,PI+.05,1.5*PI-.05,12,GREEN,2.3,true)

func _battery(u,p:Vector2,level:float):
 u.draw_rect(Rect2(p.x-16,p.y-9,32,18),FAINT,false,2.)
 u.draw_rect(Rect2(p.x+16,p.y-4,4,8),FAINT)
 var col:=GREEN if level>.25 else CORAL
 for i in 4:
  var amount:=clampf(level*4.-i,0.,1.)
  u.draw_rect(Rect2(p.x-13+i*7,p.y-6,5*amount,12),col)

func _horizon(u,c:Vector2,r:float,body:Basis):
 var up:=body.transposed()*Vector3.UP
 var line:=Vector2(up.y,up.x).normalized()
 if line.length_squared()<.5:line=Vector2.RIGHT
 var down:=Vector2(-line.y,line.x)
 var shift:=-asin(clampf(up.z,-1.,1.))*r*.80
 _disk(u,c,r,SKY)
 # Дуга земли ограничена окружностью прибора, даже при полном крене.
 # При вертикальном пикировании концы полной дуги совпадают.
 # Тогда рисуем целый диск. Коротким дугам достаточно нескольких вершин.
 if shift<=-r+.1:
  _disk(u,c,r,LAND)
 elif shift<r-.1:
  var alpha:=acos(clampf(shift/r,-1.,1.))
  var segments:=maxi(3,ceili(37.*alpha/PI))
  var pts:=PackedVector2Array()
  for i in segments+1:
   pts.append(c+down.rotated(lerpf(-alpha,alpha,float(i)/segments))*r)
  u.draw_colored_polygon(pts,LAND)
 if absf(shift)<r:
  var d:=sqrt(maxf(0.,r*r-shift*shift))
  u.line(c+down*shift-line*d,c+down*shift+line*d,Color.WHITE,1.8)
 for i in [-2,-1,1,2]:
  var y:float=shift+i*r*.21
  if absf(y)>r*.8:continue
  var x:=r*(.33 if absi(i)==2 else .16)
  u.line(c+down*y-line*x,c+down*y+line*x,Color("ffffffd6"),1.4)
 for i in range(-3,4):
  var dir:=Vector2.UP.rotated(i*PI/6.)
  u.line(c+dir*r*.85,c+dir*r*.97,Color.WHITE,2.)
 for side in [-1,1]:
  var a:=c+Vector2(side*r*.69,0)
  var b:=c+Vector2(side*r*.21,0)
  for col in [INK,GOLD]:
   var thick:=5. if col==INK else 2.8
   u.line(a,b,col,thick)
   u.line(b,b+Vector2(0,6),col,thick)
 _disk(u,c,3.3,GOLD)
 u.circle(c,r,INK,1.6)

func _compass(u,c:Vector2,r:float):
 _disk(u,c,r,Color("f7f9f8"))
 u.circle(c,r,LINE,1.5)
 for i in 32:
  var dir:=Vector2.UP.rotated(TAU*i/32.)
  var shade:=CORAL if i==0 else FAINT
  u.line(c+dir*r*.97,c+dir*r*(.84 if i%4==0 else .92),shade,1.3)
  if i%8==0:
   var p:=c+dir*r*.68
   u.label(["С","В","Ю","З"][i/8],p.x,p.y+5,14,shade,u.B,1)
 var north:=Vector2.UP.rotated(deg_to_rad(heading))
 var right:=north.orthogonal()
 for sign_y in [-1.,1.]:
  u.draw_colored_polygon(PackedVector2Array([c+north*r*sign_y*.58,c+right*r*.14,c-right*r*.14]),CORAL if sign_y>0 else INK)
 _disk(u,c,2.,Color.WHITE)

func _instruments(u,x:float,room:float):
 var width:=210.
 var height:=clampf(room-74.,145.,227.)
 var a:=Vector2(x-width,65.)
 var dial:=minf(97.,height*.48)
 _plate(u,Rect2(a,Vector2(width,dial)),int(dial*.5))
 var center:Vector2=a+Vector2(width*.25,dial*.5)
 var radius:=dial*.444
 _horizon(u,center,radius,u.game.quad.get_global_transform_interpolated().basis)
 _compass(u,center+Vector2(width*.5,0),radius)
 var b:=a+Vector2(0,dial+6.)
 var box:=height-dial-6.
 _plate(u,Rect2(b,Vector2(width,box)))
 var data:=[["Высота","%.1f м"%altitude],["Скорость","%.1f км/ч"%(u.game.ground_speed*3.6)],["До старта","%d м"%roundi(home_distance)],["Курс","%03d°"%(roundi(heading)%360)]]
 var rows:=clampi(floori(box/28.),2,4)
 for i in rows:
  var base:=b.y+box*(float(i)+.5)/rows+6.
  if i>0:u.line(Vector2(b.x+12,b.y+box*i/rows),Vector2(x-12,b.y+box*i/rows),LINE,1.)
  u.label(data[i][0],b.x+11,base,17,FAINT,u.R)
  u.label(data[i][1],x-11,base,19,INK,u.B,2)

func _map(u,edge:float):
 var g=u.game
 var center:Vector2=u.left_center
 var radius:float=u.radius+19.
 var available:float=u.w*.5-252.-center.x-radius-15.
 var size:=Vector2(clampf(available,130.,179.),111.)
 var origin:=Vector2(center.x+radius+13.,u.h-u.hud.bottom-size.y-23.)
 if available<130.:
  origin=Vector2(edge,66.)
  size=Vector2(145.,minf(105.,center.y-radius-151.))
 var box:=Rect2(origin,size)
 _plate(u,box)
 var field:=box.grow(-4.)
 var mid:=field.get_center()
 u.draw_rect(field,Color("d3e2cf"))
 var p:Vector3=g.quad.position
 var here:=Vector2(p.x,p.z)
 var px:=field.size.x/420.
 var prev:=[Vector2.INF,Vector2.INF,Vector2.INF]
 var widths:=[6.,4.5,2.4]
 var colors:=[Color("77b2cd"),Color("788287"),Color("bc935d")]
 for j in 25:
  var dy:=field.size.y*(float(j)/24.-.5)
  var z:=here.y+dy/px
  var road:float=g.course.road_x(z)
  var paths:=[road-67.-18.*sin(.026*z)-6.*sin(.054*z),road,g.course.dirt_x(z)]
  for i in 3:
   var at:=mid+Vector2((paths[i]-here.x)*px,dy)
   var half:float=(field.size.x-widths[i])*.5
   if prev[i]!=Vector2.INF and absf(at.x-mid.x)<half and absf(prev[i].x-mid.x)<half:
    u.line(prev[i],at,colors[i],widths[i])
   prev[i]=at
 var scale_end:=field.end-Vector2(7.,8.)
 var scale_start:=scale_end-Vector2(100.*px,0)
 u.line(scale_start,scale_end,INK,2.)
 for pt in [scale_start,scale_end]:u.line(pt,pt-Vector2(0,4),INK,2.)
 u.label("100 м",scale_end.x,scale_end.y-6,13,INK,u.B,2)
 var pad:=mid+(Vector2(g.lift.PAD.x,g.lift.PAD.z)-here)*px
 if field.grow(-9).has_point(pad) and pad.distance_to(mid)>12.:
  _disk(u,pad,9,INK)
  u.label("H",pad.x,pad.y+5,13,Color.WHITE,u.B,1)
 if g.lift.flying:
  var goal:=mid+(Vector2(g.lift.destination.x,g.lift.destination.z)-here)*px
  var diff:=goal-mid
  var scale:=maxf(1.,maxf(absf(diff.x)/(size.x*.5-11.),absf(diff.y)/(size.y*.5-11.)))
  goal=mid+diff/scale
  u.line(mid,goal,CORAL,2.)
  u.circle(goal,5.,CORAL,2.)
 var n:=Vector2.UP.rotated(deg_to_rad(heading))
 var z:=n.orthogonal()
 var poly:=PackedVector2Array([mid+n*12.,mid-n*8.+z*8.,mid-n*4.,mid-n*8.-z*8.,mid+n*12.])
 u.draw_colored_polygon(poly.slice(0,4),CORAL)
 u.draw_polyline(poly,Color.WHITE,1.5,true)
 u.label("С",origin.x+15,origin.y+23,15,INK,u.B,1)
 if g.workshop.nav and not g.lift.flying:
  u.buttons.route_map=box
  u.hud.exclusion.append(box)

func draw(u):
 cards.clear()
 var g=u.game
 var edge:=maxf(15.,u.hud.inset+9.)
 var end:float=u.w-edge
 var left:=edge
 var body:Basis=g.quad.global_basis
 heading=fposmod(rad_to_deg(atan2(-body.z.x,body.z.z)),360.)
 home_distance=g.quad.position.distance_to(g.home)
 altitude=maxf(0.,g.quad.position.y-g.course.ground_y(g.quad.position)-.061)
 panel_top=u.right_center.y-u.radius-119.<301.
 u.draw_rect(Rect2(0,0,u.w,56.),LIGHT)
 u.line(Vector2(0,56),Vector2(u.w,56),SHADOW,2.)
 var tail:=end-195.
 _key(u,"hud_switch",Rect2(tail,4.,77.,48.),"OSD",true)
 _key(u,"pause",Rect2(tail+84,4.,111.,48.),"Пауза",false)
 var room:float=u.right_center.y-u.radius-19.
 if panel_top:
  tail-=133.
  _key(u,"hover",Rect2(tail,4.,126.,48.),"В Acro" if g.lift.held and not g.lift.flying else "Зависнуть",false)
 else:room-=100.
 var span:=tail-left-14.
 var mode:="МАРШРУТ" if g.lift.flying else ("ЗАВИСАНИЕ" if g.lift.held else "ACRO")
 if not g.armed:mode="ВЫКЛ."
 var y:=35.
 var ratio:=span/920.
 var pos:=left+8.
 u.label("VAMPIRE",pos,y,21,INK,u.B)
 var mode_x:=pos+maxf(113.,149.*ratio)
 _disk(u,Vector2(mode_x,28),5.,GREEN if g.armed else CORAL)
 u.label(mode,mode_x+13,y,18,INK,u.B)
 var clock_x:=left+maxf(268.,336.*ratio)
 _watch(u,Vector2(clock_x,28))
 u.label("%02d:%02d"%[int(g.flight_seconds)/60,int(g.flight_seconds)%60],clock_x+19,y,20,INK,u.B)
 var network_x:=left+maxf(376.,457.*ratio)
 _dish(u,Vector2(network_x,25))
 u.label("Starlink",network_x+25,y,20,GREEN,u.B)
 var battery_x:=left+maxf(504.,612.*ratio)
 _battery(u,Vector2(battery_x,28),g.battery)
 u.label("%d%%"%roundi(g.battery*100.),battery_x+27,y,20,INK,u.B)
 if span>825.:u.label("%.1f V"%g.voltage,battery_x+95,y,19,FAINT,u.R)
 if g.settings.counter:u.label("%d FPS"%Engine.get_frames_per_second(),tail-14,y,17,FAINT,u.B,2)
 _instruments(u,end,room)
 _map(u,edge)
