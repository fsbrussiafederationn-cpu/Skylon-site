extends Node3D
## Игровой вид сверху. Попадание — отложенное событие внутри текущей сцены.
const STOCK:=60
const LIMIT:=900.
const Gear=preload("res://gear_model.gd")
var carried:=false
var active:=false
var stock:=STOCK
var reach:=300.
var facing:=0.
var delay:=0.
var cooldown:=0.
var aim:=Vector3.ZERO
var pending:=Vector3.ZERO
var center:=Vector3.ZERO
var overview:=Camera3D.new()
var prop:MeshInstance3D
var player
var zoomed:=false
var local_view:=false
var loaded:=true
var game
var near_base:bool:
 get:
  var offset:Vector3=player.position-player.camp.medic
  return absf(offset.x)<25. and absf(offset.z)<20.

func setup(p):
 player=p
 game=p.game
 add_child(overview)
 overview.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 overview.fov=52.
 overview.near=.3
 overview.far=800.
 prop=build_model()
 prop.scale=Vector3.ONE*.001
 add_child(prop)
 prop.hide()

# Декоративная сценическая модель в единой сетке с окраской вершин.
func build_model()->MeshInstance3D:
 var m:=Gear.new()
 var top:=Vector3(0,830,-360)
 var axis:=top.normalized()
 m.tube(Vector3.ZERO,Vector3.UP*48,227,Gear.DARK,209,12)
 m.tube(Vector3.UP*48,Vector3.UP*62,166,Gear.OLIVE,149,12)
 m.tube(Vector3.UP*42,top,70,Gear.OLIVE,64,18)
 for h in [.14,.18,.59,.65,.95,1.]:
  var a:Vector3=top*h
  m.tube(a-axis*14,a,78,Gear.GRAPHITE if h<.9 else Gear.STEEL,76,18)
 m.tube(top,top+axis*2,56,Color("080907"),54,18)
 for side in [-1,1]:
  var pt:=Vector3(side*305.,35,-535)
  m.tube(pt,top*.62,23,Gear.STEEL,35,10)
  m.box(pt,Vector3(102,56,91),Gear.OLIVE)
  m.tube(pt.lerp(top*.62,.43),top*.32,11,Gear.DARK)
  m.box(Vector3(side*85,520,-219),Vector3(36,52,119),Gear.TAN)
 return m.mesh()

func reset():
 stow()
 carried=false
 stock=STOCK
 reach=300.
 delay=0.
 cooldown=0.
 zoomed=false
 loaded=true

func toggle():
 if active:
  stow()
  return
 if not carried:
  if not near_base:
   player.notify("Забери миномёт в лагере у медпункта")
   return
  carried=true
  player.inventory=false
  player.release()
  player.effects.sound("cloth",.7)
  player.notify("Миномёт в рюкзаке  •  Установи на открытом месте")
  return
 if player.effects.live or delay>0.:
  player.notify("Дождись попадания")
  return
 var forward:=Vector3.FORWARD.rotated(Vector3.UP,player.yaw)
 center=player.position+forward*1.35
 center.y=game.course.ground_y(center)
 for i in 12:
  if player.blocked(center+Vector3.UP*(.2+.34*i)):
   player.notify("Впереди препятствие или крыша")
   return
 if absf(center.y-player.position.y)>.45:
  player.notify("Найди ровное место")
  return
 player.inventory=false
 player.release()
 player.effects.sound("mortar_load",.66)
 prop.position=center
 prop.rotation.y=player.yaw
 prop.show()
 active=true
 local_view=true
 player.hands.hide()
 facing=player.yaw
 game.ui.release_sticks()
 overview.make_current()
 focus()

func stow():
 if not active:return
 active=false
 player.hands.show()
 prop.hide()
 player.cam.make_current()
 game.course.tick(player.position)
 game.ui.release_sticks()

func focus():
 aim=center+Vector3.FORWARD.rotated(Vector3.UP,facing)*reach
 aim.x=clampf(aim.x,-3999.,3999.)
 aim.z=clampf(aim.z,-3999.,3999.)
 aim.y=game.course.ground_y(aim)+.12
 if local_view:
  overview.position=player.position+Vector3.UP*1.57+Vector3.RIGHT.rotated(Vector3.UP,player.yaw)*.54
  overview.look_at(center+Vector3.UP*.53)
  game.course.tick(player.position)
  return
 var height:=43. if zoomed else 112.
 overview.position=aim+Vector3(0,height,height*.25)
 overview.look_at(aim)
 game.course.tick(aim)

func drag(d:Vector2):
 if not active:return
 if local_view:
  facing=wrapf(facing-d.x*.005,-PI,PI)
  reach=clampf(reach-d.y*.97,12.,LIMIT)
  prop.rotation.y=facing
  focus()
  return
 # Смещение указателя в плоскости экрана, ограниченное игровым кругом.
 var shift:Vector3=(aim-center)+Vector3(d.x,0,d.y)*(.115 if zoomed else .28)
 reach=clampf(Vector2(shift.x,shift.z).length(),12.,LIMIT)
 facing=atan2(-shift.x,-shift.z)
 focus()

func fire():
 if not active or stock==0 or cooldown>0. or delay>0.:return
 stock-=1
 delay=1.35
 cooldown=2.1
 pending=aim
 loaded=false
 player.effects.sound("mortar",.92)

func tick(dt:float):
 if cooldown>0.:
  cooldown=maxf(0.,cooldown-dt)
  if cooldown<.55 and not loaded and stock>0:
   loaded=true
   if active:player.effects.sound("mortar_load",.6)
 if delay>0.:
  delay=maxf(0.,delay-dt)
  if delay<=0.:
   game.field_burst(pending)
   if game.last_hits>0:player.notify("Поражено   +%d"%game.last_hits)
 if active:
  var d:=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
  if d.length_squared()>.01:drag(d*dt*510.)
  prop.position.y=center.y-.067*smoothstep(1.86,2.1,cooldown)
  if local_view:
   prop.rotation.y=facing
   return
  overview.position.y=aim.y+(43. if zoomed else 112.)+.42*sin(cooldown*41.)*smoothstep(1.8,2.1,cooldown)

func draw(u):
 var mid:=Vector2(u.w,u.h)*.5
 var x:=maxf(44.+u.ox,u.hud.inset+21.)
 var y:float=u.h-u.hud.bottom-34.
 var gold:Color=u.LIME
 var pale:Color=u.WHITE
 var bg:=Color("0c191fe6")
 u.panel(Rect2(x,26,319,84),bg,9)
 u.label("МИНОМЁТ",x+19,61,24,gold)
 u.label("Осталось в лагере",x+19,89,17,pale)
 u.label("%02d / 60"%stock,x+299,77,29,pale,u.B,2)
 u.icon("pause",Vector2(u.w-x-32,59))
 u.panel(Rect2(mid.x-130,29,260,55),bg,6)
 u.label("%d м    /    900 м"%roundi(reach),mid.x,65,23,pale,u.B,1)
 if not local_view:
  for i in 4:
   var v:=Vector2.RIGHT.rotated(i*PI*.5)
   u.line(mid+v*11,mid+v*38,Color.BLACK,5.)
   u.line(mid+v*11,mid+v*38,pale,2.)
  u.circle(mid,24.,gold,2.)
  u.draw_circle(mid,3.,gold)
  if cooldown>0.:
   u.draw_arc(mid,44.,-PI*.5,-PI*.5+TAU*(1.-cooldown/2.1),54,gold,4.,true)
  if delay>0. and not overview.is_position_behind(pending):
   var point:Vector2=overview.unproject_position(pending)/u.scale_ui
   u.circle(point,15.+delay*16.,Color("ff7143"),3.)
 u.button("mortar",Rect2(x,y-67,174,67),"Свернуть",false,21)
 u.button("mortar_view",Rect2(x,y-155,174,70),"Карта" if local_view else "У позиции",local_view,22)
 if not local_view:u.button("zoom_map",Rect2(x,y-236,108,66),"1×" if zoomed else "2,6×",false,22)
 u.button("mortar_fire",Rect2(u.w-x-194,y-102,194,102),"Огонь" if cooldown<=0. and stock>0 else ("Пусто" if stock==0 else "%.1f с"%cooldown),cooldown<=0. and stock>0,27)
 u.button("further",Rect2(u.w-x-142,y-270,142,65),"+ 25 м",false,21)
 u.button("nearer",Rect2(u.w-x-142,y-195,142,65),"− 25 м",false,21)
 u.osd("Веди пальцем или открой карту" if local_view else "Проведи пальцем для перемещения прицела",mid.x,y-28,19,pale,1)
 if local_view:
  u.osd("Направление   %03d°"%roundi(fposmod(-rad_to_deg(facing),360.)),x+15,146,20,gold)
  if cooldown>0.:u.osd("Перезарядка   %.1f с"%cooldown,x+15,183,20,pale)
 u.osd("Поражено  %d / %d"%[game.scouts.eliminated,game.scouts.total],mid.x,117,19,pale,1)
