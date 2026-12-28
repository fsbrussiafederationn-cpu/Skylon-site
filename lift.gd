extends RefCounted
## Состояние тяжёлого аппарата в пределах одного игрового раунда.
## Координаты относятся только к сцене Godot. Нет интеграции с аппаратурой.
const PAD:=preload("res://camp.gd").PAD
const SERVICE:=10.
const LOADS:=["Без подвески","1 снаряд","2 снаряда","3 снаряда","4 снаряда","ТМ-64"]
var capacity:=4
var rounds:=4
var loading:=0.
var falling:=0.
var destination:=Vector3.ZERO
var flying:=false
var held:=false
var downward:=false
var return_pad:=false
var map_visible:=false
var map_box:=Rect2()
var mark:=Vector2.ZERO
var offset:=Vector2.ZERO
var span:=1200.
var message:=""
var notice:=0.
var impact:=Vector3.ZERO
var speed:=0.
var package:Node3D
var released:=Vector3.ZERO
var g

func configure(index:int):
 capacity=posmod(index,LOADS.size())
 reset_stock()

func reset_stock():
 rounds=1 if capacity==5 else capacity
 loading=0.
 falling=0.
 notice=0.
 message=""

func clear_mesh():
 if is_instance_valid(package):
  package.hide()
  package.queue_free()
 package=null

func cancel():
 clear_mesh()
 flying=false
 held=false
 map_visible=false
 downward=false
 return_pad=false
 loading=0.
 falling=0.
 if g!=null:g.pov.rotation.z=0.

func set_hold():
 if not g.armed:return
 held=true
 flying=false
 g.quad.enabled=false
 g.quad.linear_velocity=Vector3.ZERO
 g.quad.angular_velocity=Vector3.ZERO
 var dir:Vector3=-g.quad.basis.z
 g.quad.rotation=Vector3(0,atan2(-dir.x,-dir.z),0)
 g.ui.release_sticks()
 g.ui.left.y=.40
 g.quad.throttle=.40
 speed=0.

func manual():
 held=false
 flying=false
 map_visible=false
 var body=g.quad
 body.airborne(body.position,0.,body.rotation.y)
 body.enabled=true
 g.ui.release_sticks()
 g.ui.left.y=.40

func flash(s:String):
 message=s
 notice=2.2

func open_map():
 if not g.workshop.nav or not g.armed:return
 set_hold()
 map_visible=true
 var p:Vector3=g.quad.position
 offset=Vector2(p.x,p.z)
 mark=offset
 span=1600.

func point(p:Vector2):
 mark=(offset+(p-map_box.get_center())*span/map_box.size.x).clampf(-3950.,3950.)

func goto_point(point_xz:Vector2,base:=false):
 if not g.workshop.nav or not g.armed:return
 set_hold()
 map_visible=false
 flying=true
 return_pad=base
 var xy:=point_xz.clampf(-3950.,3950.)
 destination=PAD if base else Vector3(xy.x,0.,xy.y)

func drop():
 if not g.armed or rounds<=0 or falling>0. or loading>0.:return
 var p:Vector3=g.quad.position
 var ground:float=g.course.ground_y(p)
 if p.y-ground<1.:
  flash("Недостаточно высоты")
  return
 rounds-=1
 falling=.84
 if capacity!=5:
  clear_mesh()
  var slot:Node3D=g.model._slots[rounds]
  package=slot.duplicate(0)
  g.add_child(package)
  var local:Transform3D=g.model.global_transform.affine_inverse()*slot.global_transform
  package.transform=g.quad.global_transform*local
  package.visible=true
  released=package.position
  package.reset_physics_interpolation()
 impact=Vector3(p.x,ground+.12,p.z)
 if g.mission==g.SEARCH:
  for i in range(72,0,-1):
   var at:=impact+Vector3.UP*(.1*i)
   if at.y<p.y and g.village.blocked(at):
    impact=at
    break
 g.model.loadout(rounds,capacity==5)

func supply(dt:float,p:Vector3):
 var maximum:=1 if capacity==5 else capacity
 var delta:=p-PAD
 if rounds>=maximum or Vector2(delta.x,delta.z).length()>4.6 or absf(delta.y)>2.5 or speed>.5 or falling>0.:
  loading=0.
  return
 loading+=dt
 if loading+.00001>=SERVICE:
  reset_stock()
  g.model.loadout(rounds,capacity==5)
  flash("Запас пополнен")

func step(dt:float):
 notice=maxf(0.,notice-dt)
 if falling>0.:
  falling=maxf(0.,falling-dt)
  if is_instance_valid(package):
   package.position=released.lerp(impact,pow(1.-falling/.84,1.8))
  if falling<=0.:
   clear_mesh()
   g.field_burst(impact)
   if g.mode!="flight":return
   if g.last_hits:flash("Поражено  +%d"%g.last_hits)
 var body=g.quad
 var p:Vector3=body.position
 speed=body.linear_velocity.length()
 if held and g.armed:
  var old:=p
  if flying:
   var diff:=destination-p
   diff.y=0.
   # Игровой маршрут из трёх отрезков. Коллизии обрабатывает общая сцена.
   var deck:=maxf(32.,g.course.ground_y(p)+27.)
   if diff.length()>.02:
    p.y=move_toward(p.y,deck,dt*11.)
    if p.y>=deck-.05:
     p+=diff.limit_length(dt*22.)
     body.rotation.y=lerp_angle(body.rotation.y,atan2(-diff.x,-diff.z),minf(1.,dt*6.))
   else:
    var height:=1.45 if return_pad else deck
    p.y=move_toward(p.y,height,dt*9.)
    if absf(p.y-height)<.01:
     set_hold()
     flash("Площадка H" if return_pad else "Точка достигнута")
  elif not map_visible:
   body.rotation.y-=g.ui.left.x*dt*1.9
   var move:=Vector3(g.ui.right.x,0.,-g.ui.right.y).limit_length().rotated(Vector3.UP,body.rotation.y)
   var up:float=g.ui.left.y-.4
   if absf(up)<.04:up=0.
   p+=dt*(move*14.+Vector3.UP*up*18.)
   p.y=maxf(p.y,g.course.ground_y(p)+.37)
  body.position=p
  speed=p.distance_to(old)/maxf(dt,.00001)
 supply(dt,p)

func action(k:String):
 match k:
  "hover":
   if held and not flying:manual()
   else:set_hold()
  "level":set_hold()
  "drop":drop()
  "down_cam":
   downward=not downward
   g._tilt()
  "route":open_map()
  "cancel_nav":
   map_visible=false
   set_hold()
  "pad":goto_point(Vector2(PAD.x,PAD.z),true)
  "map_go":goto_point(mark)
  "map_close":map_visible=false
  "map_zoom":
   offset=mark
   span=320. if span>500. else 1600.
  "map_full":
   offset=Vector2.ZERO
   span=8000.

func map_pos(xz:Vector2)->Vector2:
 return map_box.get_center()+(xz-offset)/span*map_box.size.x

func _pin(u,p:Vector2,title:String,c:Color):
 var at:=map_pos(p)
 if not map_box.grow(-6.).has_point(at):return
 u.draw_circle(at,6,c,true,-1,true)
 u.label(title,at.x+12,at.y-6,16,c)

func draw_map(u):
 u.buttons.clear()
 var mid:=Vector2(u.w,u.h-u.hud.bottom)*.5
 var start:=mid-Vector2(510,290)
 var x:=start.x+634.
 var y:=start.y
 var gold:Color=u.LIME
 var white:Color=u.WHITE
 u.draw_rect(Rect2(0,0,u.w,u.h),Color("041417bd"))
 u.panel(Rect2(start,Vector2(1020,580)),Color("0f1d21fa"),10,Color("586766"))
 map_box=Rect2(start+Vector2(20,20),Vector2(540,540))
 u.buttons.chart=map_box
 u.draw_rect(map_box,Color("213434"))
 for i in 11:
  var a:=map_box.position+Vector2(54*i,54*i)
  u.line(Vector2(a.x,map_box.position.y),Vector2(a.x,map_box.end.y),Color("466161"),1.)
  u.line(Vector2(map_box.position.x,a.y),Vector2(map_box.end.x,a.y),Color("466161"),1.)
 for i in 2:
  var previous:=Vector2.INF
  for j in 121:
   var z:=offset.y+span*(float(j)/120.-.5)
   var road:float=g.course.road_x(z) if i==0 else g.course.dirt_x(z)
   var at:=map_pos(Vector2(road,z))
   if previous!=Vector2.INF and map_box.grow(.5).has_point(at) and map_box.grow(.5).has_point(previous):
    u.line(previous,at,Color("819da1") if i==0 else Color("8c7958"),2.)
   previous=at
 _pin(u,Vector2(PAD.x,PAD.z),"H",gold)
 if g.mission==g.SEARCH:_pin(u,Vector2(32.,12.),"Деревня",white)
 var pos:Vector3=g.quad.position
 _pin(u,Vector2(pos.x,pos.z),"",Color("72edb2"))
 var target:=map_pos(mark)
 u.brackets(target,15.,gold,2.4)
 u.label("Маршрут",x,y+60,35,white,u.I)
 u.button("pause",Rect2(x+231,y+19,121,54),"Пауза",false,19)
 u.label("Коснись точки на карте",x,y+101,19,u.MUTED)
 u.label("X   %d       Z   %d"%[roundi(mark.x),roundi(mark.y)],x,y+150,25,gold)
 u.label("Одна клетка   %d м"%roundi(span*.1),x,y+186,18,u.MUTED,u.R)
 u.button("map_zoom",Rect2(x,y+214,170,59),"Ближе" if span>500. else "Дальше",false,20)
 u.button("map_full",Rect2(x+182,y+214,170,59),"Вся карта",false,20)
 u.button("map_go",Rect2(x,y+297,352,74),"Лететь к точке",true,23)
 u.button("pad",Rect2(x,y+392,352,67),"В лагерь   /   H",false,22)
 u.button("map_close",Rect2(x,y+491,352,60),"Закрыть",false,20)

func draw(u):
 var x:float=u.w*.5
 var base:float=u.h-u.hud.bottom-21.
 u.button("drop",Rect2(x-98,base-77,196,77),"Сброс   × %d"%rounds,rounds>0 and falling<=0. and loading==0.,23)
 u.button("down_cam",Rect2(x-240,base-77,130,77),"Вперёд" if downward else "Вниз",false,20)
 if g.workshop.nav:u.button("cancel_nav" if flying else "route",Rect2(x+110,base-77,130,77),"Стоп" if flying else "Маршрут",false,20)
 var status:=""
 if loading>0.:status="Площадка H    ·    Загрузка  %.1f с"%(SERVICE-loading)
 elif notice>0.:status=message
 elif flying:status="К точке    ·    %d м"%roundi(g.quad.position.distance_to(destination))
 elif rounds<(1 if capacity==5 else capacity):
  var pad:Vector3=g.quad.to_local(PAD)
  var side:=atan2(pad.x,-pad.z)
  var cue:="впереди" if absf(side)<.16 else ("справа" if side>0. else "слева")
  if absf(side)>2.7:cue="сзади"
  status="Площадка H   ·   %d м   ·   %s"%[roundi(g.quad.position.distance_to(PAD)),cue]
 if status:u.osd(status,x,base-99,20,u.LIME,1)
 if held and not flying and "left" not in u.fingers.values() and absf(u.left.y-.4)>.04:
  u.button("level",Rect2(x-89,151,178,54),"Держать высоту",false,18)
