extends RefCounted
## Отдельная карта касаний. Один палец сохраняет выбранную роль до отпускания,
## даже если при движении он оказался над другой кнопкой.
const INK:=Color("0d171be8")
const PANEL:=Color("0d171bc4")
const FACE:=Color("101c20a1")
const PALE:=Color("eaf2f1")
const MUTED:=Color("b1c2c3")
const EDGE:=Color("e4f0e867")
const HONEY:=Color("ffc561")
const MINT:=Color("91efbe")
const HURT:=Color("ff856e")
const ACTIONS:={"reload":"Смена магазина","throw":"Бросок","kit":"Аптечка","strap":"Жгут","tourniquet":"Турникет","launch":"Запуск дрона"}
const MED:={"kit":"Аптечка","strap":"Жгут","tourniquet":"Турникет"}
const WIND:=["С","СВ","В","ЮВ","Ю","ЮЗ","З","СЗ"]
var held:={}
var previous:={}
var panel_area:=Rect2()
var _player
var _inventory:=false

func clear():
 held.clear()
 previous.clear()
 if is_instance_valid(_player):
  _player.stop_motion()
  _player.firing=false

func touch(ui,player,id:int,p:Vector2,phase:int):
 _player=player
 if player.inventory!=_inventory:return
 if phase==1:
  var key:=""
  for k:String in ui.buttons:
   if ui.buttons[k].has_point(p):
    key=k
    break
  if key=="":
   if player.inventory:
    if panel_area.has_point(p):return
    key="dismiss"
   elif player.mortar.active:
    if "look" in held.values():return
    key="look"
   elif p.distance_to(ui.left_center)<=ui.radius+32. and not held.values().has("stick"):
    key="stick"
   elif not held.values().has("look"):
    key="look"
   else:return
  if key in held.values():return
  held[id]=key
  previous[id]=p
  if key=="fire":
   player.firing=true
   player.command("fire")
 if not held.has(id):return
 var k:String=held[id]
 if phase<0:
  held.erase(id)
  previous.erase(id)
  if k=="stick":player.stick=Vector2.ZERO
  elif k=="fire":player.firing=false
  elif k=="dismiss" and player.inventory and not panel_area.has_point(p):
   clear()
   player.command("bag")
  elif ui.buttons.has(k) and ui.buttons[k].has_point(p):
   var was_launching:bool=player.action=="launch"
   player.command(k)
   # Не отбираем стик и обзор, если действие отвергнуто во время анимации.
   if player.inventory!=_inventory or (player.action=="launch" and not was_launching):clear()
  return
 if k=="stick":
  var raw:Vector2=((p-ui.left_center)/ui.radius).limit_length()
  player.stick=raw.normalized()*clampf((raw.length()-.08)/.92,0.,1.)
 elif (k=="look" or k=="fire") and phase==0 and not player.inventory:
  player.look(p-previous[id])
 previous[id]=p

func _path(u,p:Vector2,a:Array,c:Color,th:=2.8,d:=1.):
 var poly:=PackedVector2Array()
 for i in range(0,a.size(),2):
  poly.append(p+Vector2(a[i]*d,a[i+1]))
 if th<=0.:u.draw_colored_polygon(poly,c)
 else:u.draw_polyline(poly,c,th,true)

func _cross(u,p:Vector2,c:Color,r:=11.):
 u.draw_rect(Rect2(p-Vector2(r*.35,r),Vector2(.7*r,r*2)),c)
 u.draw_rect(Rect2(p-Vector2(r,r*.35),Vector2(r*2,.7*r)),c)

func _glyph(u,key:String,p:Vector2,c:Color):
 match key:
  "bag":
   _path(u,p,[-6,-12,-6,-17,6,-17,6,-12],c)
   _path(u,p,[-13,14,-13,-6,-8,-12,8,-12,13,-6,13,14,-13,14],c)
   _path(u,p,[-8,10,-8,3,8,3,8,10],c,2.)
   u.line(p+Vector2(-6,-4),p+Vector2(6,-4),c)
  "sprint":
   u.draw_circle(p+Vector2(9,-15),4.6,c,true,-1,true)
   _path(u,p,[-14,0,-8,-8,3,-7,-4,4,6,9,10,19],c,4.)
   _path(u,p,[3,-7,9,0,17,-4],c,3.8)
   _path(u,p,[-3,2,-11,11,-22,9],c,4.)
   _path(u,p,[-21,-8,-15,-8],c,2.)
  "throw":
   _path(u,p,[-8,-7,4,-10,11,0,12,8,8,14,0,17,-8,14,-11,7,-8,-7],c)
   _path(u,p,[-7,-9,-9,-14,2,-17,12,-14,20,-4],c)
   u.circle(p+Vector2(-13,-12),4.6,c,2.)
   _path(u,p,[-4,-7,2,15],c,2.)
   _path(u,p,[-9,2,8,-3],c,2.)
   _path(u,p,[-10,9,11,4],c,2.)
  "fire":
   for i in 12:
    var d:=Vector2.UP.rotated(i*TAU/12.)
    u.line(p+d*22.,p+d*(31. if i%2==0 else 26.),c,3.1)
   _path(u,p,[0,-17,7,-6,7,10,-7,10,-7,-6,0,-17],c,0.)
   u.line(p+Vector2(-7,15),p+Vector2(7,15),c,3.6)
  "aim":
   u.circle(p,14.,c,2.7)
   u.draw_circle(p,2.2,c,true,-1,true)
   for i in 4:
    var d:=Vector2.UP.rotated(i*PI*.5)
    u.line(p+d*8.,p+d*20.,c,2.8)
  "left","right":
   var s:=1. if key=="right" else -1.
   u.draw_circle(p+Vector2(9.*s,-11),4.6,c,true,-1,true)
   _path(u,p,[-17,16,-7,16,-7,-16],c,2.7,s)
   _path(u,p,[-1,16,-1,6,6,-3,13,2,8,10,8,16],c,3.5,s)
   _path(u,p,[-18,1,-11,1],c,2.4,s)
  "launch":
   for sign_x in [-1,1]:
    for sign_y in [-1,1]:
     var r:=Vector2(14*sign_x,10*sign_y)
     u.line(p,p+r*.78,c,2.7)
     u.circle(p+r,5.9,c,2.3)
   u.draw_rect(Rect2(p-Vector2(5,7),Vector2(10,14)),c)
  "reload":
   u.draw_arc(p,13.,-.4,4.76,38,c,2.9,true)
   _path(u,p,[-2,-20,7,-13,-2,-6],c,0.)
  "kit":
   _path(u,p,[-7,-11,-7,-15,7,-15,7,-11],c)
   u.draw_rect(Rect2(p+Vector2(-18,-10),Vector2(36,25)),c,false,2.8,true)
   _cross(u,p+Vector2(0,2.5),c,8.)
  "strap":
   for n in 3:u.circle(p+Vector2(-4,1),13.-4*n,c,1.9)
   _path(u,p,[-4,-12,13,-12,13,-4,7,-4],c,2.6)
  "tourniquet":
   _path(u,p,[-16,-3,-5,-3,-5,7,-16,7,-16,-3],c)
   _path(u,p,[5,-3,16,-3,16,7,5,7,5,-3],c)
   _path(u,p,[0,-9,0,11],c,3.6)
   _path(u,p,[-9,-9,9,-9],c,4.)
  "pause":
   for side in [-1.,1.]:u.line(p+Vector2(5*side,-10),p+Vector2(5*side,10),c,5.)

func _key(u,key:String,pos:Vector2,r:float,on:=false):
 var hot:bool=on or key in held.values()
 var fill:Color=Color("80521ee0") if hot else (Color("362914a6") if key=="fire" else FACE)
 var c:Color=HONEY if hot or key=="fire" else PALE
 u.buttons[key]=Rect2(pos-Vector2.ONE*(r+3),Vector2.ONE*(r*2+6))
 u.draw_circle(pos,r,fill,true,-1,true)
 u.circle(pos,r,c if hot or key=="fire" else EDGE,2.25 if hot else 1.5)
 if key=="fire":u.circle(pos,r-6.,Color("ffd0826b"),1.7)
 _glyph(u,key,pos,c)

func _health(u,p,at:Vector2):
 var tone:=MINT if p.hp>55. else (HONEY if p.hp>25. else HURT)
 u.panel(Rect2(at,Vector2(246,55)),PANEL,8)
 _cross(u,at+Vector2(25,27),tone,10.)
 u.label(str(ceili(p.hp)),at.x+45,at.y+37,28,PALE)
 for i in 10:
  var bar:=Rect2(at+Vector2(100+i*13,21),Vector2(10,14))
  u.draw_rect(bar,Color("d9ede535"))
  bar.size.x*=clampf(p.hp*.1-i,0.,1.)
  u.draw_rect(bar,tone)

func _bearing(u,p:Vector2,angle:float,tone:Color,s:String):
 var d:=Vector2.UP.rotated(angle)
 var side:=d.orthogonal()
 u.draw_colored_polygon(PackedVector2Array([p+d*11.,p-d*9.+side*8.,p-d*5.,p-d*9.-side*8.]),tone)
 u.label(s,p.x+19,p.y+7,18,tone)

func _compass(u,p):
 var x:float=u.w*.5
 var heading:=fposmod(-rad_to_deg(p.yaw),360.)
 u.panel(Rect2(x-216,16,432,74),PANEL,8)
 for i in range(-9,11):
  var value:=floori(heading/5.)*5+i*5
  var tx:float=x+(value-heading)*4.45
  if absf(tx-x)>198. or absf(tx-x)<42.:continue
  var big:bool=value%15==0
  u.line(Vector2(tx,44),Vector2(tx,44-(10 if big else 5)),PALE if big else EDGE,1.8)
  if big:
   var label:=str(posmod(value,360))
   if value%45==0:label=WIND[posmod(value,360)/45]
   u.label(label,tx,31,14,PALE,u.B,1)
 u.label("%03d°"%posmod(roundi(heading),360),x,42,23,HONEY,u.B,1)
 u.line(Vector2(x-199,51),Vector2(x+199,51),Color("ffffff25"),1.)
 for i in 2:
  var diff:Vector3=(p.camp.medic if i==0 else p.game.village.entrance)-p.position
  var angle:float=atan2(diff.x,-diff.z)+p.yaw
  var dist:=roundi(Vector2(diff.x,diff.z).length())
  var label:=("Медпункт   " if i==0 else "Деревня   ")+str(dist)+" м"
  _bearing(u,Vector2(x-183+i*202,69),angle,MINT if i==0 else PALE,label)

func _draw_controls(u,p,edge:float,base:float):
 var right:float=u.w-edge
 var pos:=Vector2(right-27.,48)
 _key(u,"pause",pos,29.)
 var launch:=Rect2(right-238,19,162,60)
 u.buttons.launch=launch
 u.panel(launch,INK,9,Color("ffce779a"))
 _glyph(u,"launch",launch.position+Vector2(35,30),HONEY)
 u.label("Запуск",launch.position.x+70,45,19,HONEY)
 u.label(p.game.drone_name,launch.position.x+70,66,16,PALE,u.R)
 var stick:=Vector2(edge+131,base-145)
 u.left_center=stick
 u.radius=92.
 u.draw_circle(stick,99.,Color("10222350"),true,-1,true)
 u.circle(stick,99.,Color("eff5f59d"),2.)
 u.circle(stick,75.,Color("e6f4f733"),1.5)
 for i in 4:
  var d:=Vector2.UP.rotated(i*PI*.5)
  var s:=d.orthogonal()
  u.draw_polyline(PackedVector2Array([stick+82.*d-7.*s,stick+d*90.,stick+82.*d+7.*s]),Color("efefefbd"),2.,true)
 var thumb:Vector2=stick+p.stick*69.
 u.draw_circle(thumb,34.,Color("eef4f1b3"),true,-1,true)
 u.circle(thumb,34.,PALE,1.7)
 _key(u,"sprint",stick+Vector2(2,-162),38.,p.sprint)
 _key(u,"bag",stick+Vector2(-96,-140),36.)
 var fire:=Vector2(right-116,base-164)
 _key(u,"fire",fire,57.,p.firing)
 _key(u,"throw",fire+Vector2(-130,-18),42.)
 u.draw_circle(fire+Vector2(-99,12),15.,INK,true,-1,true)
 u.label(str(p.grenades),fire.x-99,fire.y+18,18,HONEY,u.B,1)
 _key(u,"aim",fire+Vector2(63,-119),40.,p.aiming)
 _key(u,"left",fire+Vector2(-133,-157),36.,p.lean<0)
 _key(u,"right",fire+Vector2(-46,-157),36.,p.lean>0)
 var ammo:=Rect2(right-278,base-74,278,70)
 u.buttons.reload=ammo
 u.panel(ammo,PANEL,8,Color("ffffff48"))
 var a:=ammo.position
 u.label("%02d"%p.ammo,a.x+18,a.y+50,43,HURT if p.ammo<=5 else PALE)
 u.label("АК-12",a.x+90,a.y+29,20,PALE)
 u.label("Запас   %d маг."%p.mags,a.x+90,a.y+52,16,MUTED)
 u.line(a+Vector2(211,12),a+Vector2(211,58),EDGE,1.)
 _glyph(u,"reload",a+Vector2(244,35),HONEY if p.mags else MUTED)
 if p.action=="reload":u.draw_rect(Rect2(a.x+6,a.y+65,266.*p.progress,3.),HONEY)

func _bag(u,p):
 var center:=Vector2(u.w,u.h-u.hud.bottom)*.5
 var pos:=center-Vector2(429,252)
 var x:=pos.x
 var y:=pos.y
 panel_area=Rect2(pos,Vector2(858,504))
 u.draw_rect(Rect2(0,0,u.w,u.h),Color("0411109f"))
 u.panel(panel_area,Color("101b1df8"),14,Color("ffffff55"))
 _glyph(u,"bag",pos+Vector2(45,41),HONEY)
 u.label("Инвентарь",x+78,y+55,35,PALE,u.I)
 u.buttons.bag=Rect2(x+776,y+12,65,58)
 for d in [1,-1]:u.line(pos+Vector2(799,42+10*d),pos+Vector2(819,42-10*d),PALE,2.8)
 u.line(pos+Vector2(30,85),pos+Vector2(828,85),Color("ffffff38"),1.)
 u.label("СОСТОЯНИЕ",x+30,y+124,17,MUTED)
 _health(u,p,pos+Vector2(30,141))
 for i in 2:
  var leg:=i==1
  var hurt:bool=p.hurt_leg if leg else p.hurt_arm
  var sel:bool=p.leg==leg
  var box:=Rect2(x+30,y+210+80*i,246,70)
  var k:="leg" if leg else "arm"
  u.buttons[k]=box
  u.panel(box,Color("383226") if sel else INK,7,HONEY if sel else EDGE)
  var a:=box.position
  u.circle(a+Vector2(24,35),9.,HONEY if sel else MUTED,2.)
  if sel:u.draw_circle(a+Vector2(24,35),5.,HONEY,true,-1,true)
  u.label("Нога" if leg else "Рука",a.x+49,a.y+29,20,PALE)
  var state:="Кровотечение" if hurt else ("Хромота" if leg and p.limp else "Без кровотечения")
  u.label(state,a.x+49,a.y+53,17,HURT if hurt else MUTED,u.R)
 u.label("МЕДИЦИНА",x+316,y+124,17,MUTED)
 var i:=0
 for key:String in MED:
  var rc:=Rect2(x+316,y+141+77*i,512,68)
  var qty:int=p.get(key)
  var ok:bool=qty>0 and (key!="kit" or p.hp<100.)
  var a:=rc.position
  u.buttons[key]=rc
  u.panel(rc,Color("263335"),7)
  _glyph(u,key,a+Vector2(37,34),MINT if qty else MUTED)
  u.label(MED[key]+"  × "+str(qty),a.x+76,a.y+28,21,PALE if qty else MUTED)
  var hint:="Восстановит до 70 ОЗ" if key=="kit" else ("На ногу  •  замедлит шаг" if p.leg else "На руку")
  u.label(hint,a.x+76,a.y+52,17,MUTED,u.R)
  u.panel(Rect2(a.x+357,a.y+9,145,50),HONEY if ok else INK,5)
  var label:="Применить" if key=="kit" else "Наложить"
  if not ok:label="Нет в запасе" if not qty else "Здоров"
  u.label(label,a.x+429,a.y+41,18,Color("172123") if ok else MUTED,u.B,1)
  i+=1
 var stock:="АК-12    %d патр.      /      Магазины    %d  (1 в оружии)      /      Гранаты    %d"%[p.ammo,p.mags+1,p.grenades]
 u.line(pos+Vector2(30,391),pos+Vector2(828,391),Color("ffffff38"),1.)
 u.label(stock,x+30,y+430,21,PALE)
 var owned:bool=p.mortar.carried
 var ready:bool=owned or p.mortar.near_base
 var status:="Миномёт в рюкзаке" if owned else ("Склад лагеря" if ready else "Доступен в лагере")
 u.label(status+"    ·    %d / 60"%p.mortar.stock,x+30,y+473,19,MINT if ready else MUTED,u.R)
 u.button("mortar",Rect2(x+514,y+443,314,52),"Установить миномёт" if owned else "Взять миномёт",ready,20)

func _reticle(u,p,center:Vector2):
 if p.action=="":
  var shift:float=(4. if p.aiming else 8.)+p.kick*13.
  for i in 4:
   var d:=Vector2.UP.rotated(i*PI*.5)
   u.line(center+d*(shift-1),center+d*(shift+10),Color("00000091"),4.)
   u.line(center+d*shift,center+d*(shift+9),PALE,2.1)
  u.draw_circle(center,1.8,HONEY,true,-1,true)
 if p.hitmark>0.:
  for i in 4:
   var d:=Vector2.UP.rotated(i*PI*.5+PI*.25)
   u.line(center+d*9,center+d*20,INK,5.)
   u.line(center+d*10,center+d*19,HONEY,3.)
 if p.action in ACTIONS:
  var origin:=Vector2(center.x,188 if p.message or p.in_camp else 130)
  u.panel(Rect2(origin-Vector2(127,26),Vector2(254,51)),PANEL,8)
  var title:String=ACTIONS[p.action]
  if p.action in ["strap","tourniquet"]:title+="  •  "+("Нога" if p.leg else "Рука")
  u.label(title,origin.x,origin.y+2,20,PALE,u.B,1)
  u.draw_rect(Rect2(origin.x-112,origin.y+11,224,4),EDGE)
  u.draw_rect(Rect2(origin.x-112,origin.y+11,224.*p.progress,4),HONEY)

func draw(u,p):
 _player=p
 if _inventory!=p.inventory:
  _inventory=p.inventory
  clear()
 var center:=Vector2(u.w,u.h)*.5
 var edge:=maxf(32.+u.ox,u.hud.inset+21.)
 var base:float=u.h-u.hud.bottom-21.
 var screen:=Rect2(0,0,u.w,u.h)
 if p.flash>0.:
  u.draw_rect(screen,Color(.77,.10,.03,p.flash*.17))
  u.draw_rect(screen,Color(.97,.15,.06,p.flash*.7),false,24.)
 if p.mortar.active:
  p.mortar.draw(u)
  return
 if not p.inventory:
  _health(u,p,Vector2(edge,21))
  var s=p.game.scouts
  u.osd("Поражено   %d / %d"%[s.eliminated,s.total],edge+4,104,18)
  var warn:="Кровотечение" if p.bleed>0. else ""
  if p.limp:warn+=("   •   " if warn else "")+"Хромота"
  if warn:u.osd(warn,edge+4,129,19,HURT)
  _compass(u,p)
  _draw_controls(u,p,edge,base)
  _reticle(u,p,center)
 else:_bag(u,p)
 var text:String=p.message
 var healing:=false
 if text=="" and p.in_camp and not p.inventory:
  healing=p.treatment_progress>0. and p.action=="" and not p.effects.live
  text="Медпункт  •  Лечение и пополнение" if healing else "Медпункт"
 if not text.is_empty():
  var y:=panel_area.end.y+38 if p.inventory else 139.
  var width:float=u.B.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+42
  u.panel(Rect2(center.x-width*.5,y-30,width,53 if healing else 43),PANEL,8)
  u.label(text,center.x,y,21,MINT if p.in_camp else PALE,u.B,1)
  if healing:
   var track:=Rect2(center.x-width*.5+21.,y+9.,width-42.,4.)
   u.draw_rect(track,EDGE)
   track.size.x*=p.treatment_progress
   u.draw_rect(track,MINT)
