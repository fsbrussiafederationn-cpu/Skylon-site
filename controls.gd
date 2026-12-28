extends Control
const B=preload("res://assets/fonts/NotoSansDisplay-Bold.ttf")
const I=preload("res://assets/fonts/NotoSansDisplay-BoldItalic.ttf")
const R=preload("res://assets/fonts/NotoSansDisplay-Regular.ttf")
const LIME=Color("ffc561")
const WHITE=Color("fafbfc")
const MUTED=Color("bfccd1")
const DARK=Color("0c151c")
const GLASS=Color("111817cd")
const LIGHT=Color("ffffff60")
const SLIDERS=[
 [["roll","Крен",100.,950.,10.,"°/с"],
 ["pitch","Тангаж",100.,950.,10.,"°/с"],
 ["yaw","Рыскание",100.,950.,10.,"°/с"],
 ["expo","Экспонента",0.,.9,.01,"%"],
 ["sens","Чувствительность",.25,1.5,.01,"%"]],
 [["tilt","Бесконечный бой",0.,60.,1.,"°"],
 ["fov","Обзор по ширине",90.,130.,1.,"°"],
 ["boost","Обзор при разгоне",0.,20.,1.,"°"],
 ["lens","Рыбий глаз",0.,.25,.005,"%"],
 ["mission_tilt","Угол в заданиях",0.,60.,1.,"°"],
 ["search_tilt","Угол в деревне",0.,60.,1.,"°"]],
 [["radius","Радиус стиков",78.,149.,1.,""],
 ["opacity","Видимость",.2,1.,.01,"%"],
 ["offset_x","Отступ от краёв",-55.,112.,1.,""],
 ["offset_y","Сдвиг вверх",-28.,112.,1.,""],
 ["dead","Мёртвая зона",0.,.24,.005,"%"]],
 [["volume","Громкость",0.,1.,.01,"%"]]]
var foot_ui:=preload("res://foot_ui.gd").new()
var hud:=preload("res://osd.gd").new()
var tab:=0
var radius:=114.
var gas_origin:=0.
var latched:=0.
var relative_control:=false
var last_drag:=Vector2.ZERO
var game
var left:=Vector2.ZERO
var right:=Vector2.ZERO
var fingers:={}
var buttons:={}
var tracks:={}
var left_center:Vector2
var right_center:Vector2
var scale_ui:=1.0
var w:=1280.
var h:=720.
var ox:=0.
var info:=false
var help_foot:=false
var first_lift:=false
var styles:={}
var fade:GradientTexture2D
var mouse_down:=false

func _ready():
 fade=GradientTexture2D.new()
 var gradient:=Gradient.new()
 gradient.offsets=PackedFloat32Array([0,.27,.54,.87,1.])
 gradient.colors=PackedColorArray([Color("080f0efa"),Color("07100fe5"),Color("0b171477"),Color("11201705"),Color("10221f18")])
 fade.gradient=gradient
 fade.width=512
 fade.height=4
 fade.fill_to=Vector2(1,0)

func clear():
 release_sticks()
 left=Vector2.ZERO
 first_lift=false
 info=false
 queue_redraw()

func release_sticks():
 foot_ui.clear()
 fingers.clear()
 right=Vector2.ZERO
 left.x=0.
 mouse_down=false
 queue_redraw()

func label(s:String,x:float,y:float,pt:int,c:=WHITE,font:Font=B,align:=0):
 var width=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
 draw_string(font,Vector2(roundf(x-align*width*.5),roundf(y)),s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,c)

func panel(rect:Rect2,c:Color,r:=15,border:=Color.TRANSPARENT):
 var key=[c,r,border]
 if not styles.has(key):
  var box:=StyleBoxFlat.new()
  box.bg_color=c
  box.set_corner_radius_all(r)
  box.anti_aliasing=true
  box.border_color=border
  if border.a>0:box.set_border_width_all(1)
  styles[key]=box
 draw_style_box(styles[key],rect)

func line(a:Vector2,b:Vector2,c:Color,t:=2.):
 draw_line(a,b,c,t,true)

func circle(p:Vector2,r:float,c:Color,t:=2.):
 draw_arc(p,r,0,TAU,90,c,t,true)

func button(key:String,rc:Rect2,txt:String,primary:=false,pt:=23):
 buttons[key]=rc
 var over=key in fingers.values()
 var fill:Color=(Color("df9a3d") if over else LIME) if primary else (Color("38464d") if over else Color("0c151abd"))
 panel(rc,fill,5,Color.TRANSPARENT if primary else Color("ffffff25"))
 label(txt,rc.get_center().x,rc.get_center().y+pt*.34,pt,DARK if primary else WHITE,B,1)

func icon(key:String,p:Vector2):
 buttons[key]=Rect2(p-Vector2(34,34),Vector2(68,68))
 panel(Rect2(p-Vector2(28,28),Vector2(56,56)),GLASS if not key in fingers.values() else Color("41535b"),16,Color("ffffff33"))
 if key=="settings":
  circle(p,10,WHITE,4.)
  circle(p,3,WHITE)
  for n in 8:
   var d=Vector2.RIGHT.rotated(n*PI/4.)
   line(p+10*d,p+14*d,WHITE,4.3)
 elif key=="pause":
  for sign_x in [-1,1]:
   panel(Rect2(p+Vector2(sign_x*6-2.5,-11),Vector2(5,22)),WHITE,2)
 elif key=="restart":
  draw_arc(p,11,-PI*.81,PI*1.07,36,WHITE,2.7,true)
  draw_colored_polygon(PackedVector2Array([p+Vector2(-12,-14),p+Vector2(-12,-3),p+Vector2(-1,-5)]),WHITE)
 elif key=="info":
  circle(p,13,WHITE,2.2)
  label("i",p.x,p.y+7,20,WHITE,B,1)
 else:
  line(p-Vector2(9,9),p+Vector2(9,9),WHITE,2.8)
  line(p-Vector2(9,-9),p+Vector2(9,-9),WHITE,2.8)

func brand(x:float,y:float):
 var p:=Vector2(x+20,y-12)
 brackets(p,19.,LIME,3.)
 line(p-Vector2(7,0),p+Vector2(7,0),LIME,2.)
 line(p-Vector2(0,7),p+Vector2(0,7),LIME,2.)
 label("FPV",x+56,y,34,LIME,I)
 line(Vector2(x+126,y-27),Vector2(x+126,y+1),LIGHT,2.)
 label("ЛЕСНОЙ ФРОНТ",x+144,y-2,26,WHITE)

func brackets(c:Vector2,d:float,tone:Color,thick:float=2.):
 for dx in [-1,1]:
  for dy in [-1,1]:
   var p:=c+Vector2(dx,dy)*d
   line(p,p-Vector2(dx*d*.45,0),tone,thick)
   line(p,p-Vector2(0,dy*d*.45),tone,thick)

func _mode_icon(k:int,p:Vector2,c:Color):
 match k:
  0:
   circle(p,12.,c,2.4)
   draw_circle(p,3.,c,true,-1,true)
   for i in 4:
    var d:=Vector2.RIGHT.rotated(i*PI*.5)
    line(p+d*9,p+d*18,c,2.3)
  1:
   for s in [-1,1]:
    var a:=p+Vector2(s*10,0)
    var angle:=PI if s==-1 else 0.
    draw_arc(a,8.,angle-2.27,angle+2.27,30,c,2.8,true)
   for s in [-1,1]:line(p+Vector2(-5,s*6),p+Vector2(5,-s*6),c,2.8)
  2:
   circle(p-Vector2(3,3),11.,c,2.8)
   line(p+Vector2(5,5),p+Vector2(16,16),c,3.8)
   draw_circle(p-Vector2(3,3),2.7,c,true,-1,true)
  3:
   draw_circle(p+Vector2(4,-14),4.,c,true,-1,true)
   for part in [[1,-7,-3,3],[-3,3,5,8],[5,8,7,17],[-3,3,-7,11],[-7,11,-14,16],[1,-7,7,1],[7,1,13,2],[1,-7,-8,-4],[-8,-4,-12,3]]:
    line(p+Vector2(part[0],part[1]),p+Vector2(part[2],part[3]),c,3.5)

func _modes(x:float,y:float,span:float):
 var labels:=["Начать задание","Бесконечный бой","Поиск пехоты","Пеший режим"]
 var cell:=(span-3*12.)*.25
 for i in 4:
  var key:String=["start","free","search","foot"][i]
  var rc:=Rect2(x+i*(cell+12.),y,cell,80.)
  buttons[key]=rc
  var down:=key in fingers.values()
  var color:=DARK if i==0 else WHITE
  panel(rc,(Color("e49834") if down else LIME) if i==0 else (Color("32444b") if down else Color("15242aec")),8,Color.TRANSPARENT if i==0 else Color("ffffff3b"))
  var pt:=clampi(int((cell-68.)/9.85),18,24)
  var tw:=B.get_string_size(labels[i],HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
  var origin:=rc.get_center()-Vector2((tw+51.)*.5,0.)
  _mode_icon(i,origin+Vector2(17.,0.),DARK if i==0 else LIME)
  label(labels[i],origin.x+51.,origin.y+pt*.34,pt,color)

func intro():
 var x:=maxf(57.+ox,hud.inset+14.)
 var span:=w-2.*x
 var vertical:=h-hud.bottom
 var extra:=vertical-720.
 var y:=146.+extra*.25+minf(0.,extra)*.32
 var lower:=vertical-222.
 var id:int=game.selected
 var primary_width:=clampf(span*.37,390.,500.)
 var chip:=(primary_width-30.)/4.
 brand(x,68.)
 icon("info",Vector2(w-104-x,56))
 icon("settings",Vector2(w-30-x,56))
 line(Vector2(x,101),Vector2(w-x,101),Color("ffffff2c"),1.)
 button("store",Rect2(w-x-435,26,276,60),"Магазин    ·    %d кр."%game.workshop.credits,false,21)
 if game.record>0:
  label("Рекорд   %d"%game.record,w-x-458,64,19,WHITE,B,2)
 draw_rect(Rect2(x,y-16,6,19),LIME)
 label("ОПЕРАЦИЯ   %02d   /   04"%(id+1),x+19,y,19,LIME)
 if game.completed&(1<<id):
  label("ВЫПОЛНЕНО",x+primary_width,y,17,Color("afeac9"),B,2)
 label(game.TITLES[id],x-3,y+77,64,WHITE,I)
 label(game.TASKS[id],x,y+118,23,WHITE,R)
 for i in 4:
  var rc:=Rect2(x+(chip+10.)*i,y+145,chip,58)
  button("mission"+str(i),rc,"%02d"%(i+1),i==id,21)
  if game.completed & (1<<i):
   draw_circle(rc.end-Vector2(11,11),3,DARK if i==id else LIME)
 var by:=lower-67.+maxf(0.,-extra)*.14
 label("ВЫБОР ДРОНА",x,by-17.,17,MUTED)
 var cw:=(primary_width-18.)/3.
 for i in 3:
  var chosen:bool=i==game.drone_id
  var rc:=Rect2(x+(cw+9.)*i,by,cw,70.)
  var key:String=["fpv","kvn","vampire"][i]
  buttons[key]=rc
  panel(rc,Color("383021ee") if chosen else Color("12242be0"),7,LIME if chosen else Color("ffffff4c"))
  label(game.airframes.NAMES[i],rc.get_center().x,by+43,22,LIME if chosen else WHITE,B,1)
  if chosen:draw_rect(Rect2(rc.position.x+12,rc.end.y-5,cw-24,3),LIME)
 var caption_drone:="Радиосвязь   •   Тяжёлый дрон"
 if game.kvn:caption_drone="КВН   •   %.1f км"%float(game.SPOOL_LENGTH/1000.)+("   •   Опоры" if game.workshop.legs else "")+("   •   ИК" if game.workshop.thermal else "")
 if game.heavy:caption_drone="Баба Яга   •   Гексакоптер"+("   •   Маршрут" if game.workshop.nav else "")
 if game.heavy and game.lift.capacity==5:caption_drone="ТМ-64    •    Без внешней модели"
 label(caption_drone,x,by+106,20,MUTED,R)
 # Both controls stay below the turntable even at a narrow aspect ratio.
 var hx:=maxf(x+primary_width+44.,w*.47)
 var width:=w-x-hx
 var base:=lower+2.
 var gap:=clampf(width*.047,19.,44.)
 var pod_width:=maxf(304.,(width-gap)*.535)
 var sw:=(width-gap-pod_width-7.)*.5
 var start:=hx+pod_width+gap
 label("ПОДВЕСКА",hx,base-17,17,WHITE)
 var count:=6 if game.heavy else 3
 for i in count:
  var b:=Vector2(hx+pod_width+8.-(count-i)*16.,base-23)
  draw_circle(b,4,LIME if (game.lift.capacity if game.heavy else game.skin)==i else Color("ffffff70"),true,-1,true)
 button("pod_prev",Rect2(hx,base,57,62),"‹",false,34)
 button("pod_next",Rect2(hx+pod_width-57,base,57,62),"›",false,34)
 var caption:String=game.lift.LOADS[game.lift.capacity] if game.heavy else game.SKINS[game.skin]
 var pt:=21
 while pt>14 and B.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x>pod_width-140.:pt-=1
 button("pod",Rect2(hx+62,base,pod_width-124,62),caption,false,pt)
 draw_rect(Rect2(hx+64,base+58,pod_width-128,3),[Color("6ddde0"),Color("ffc652"),Color("ff693a")][game.skin])
 label("СТАРТ ДРОНА",start,base-17,17,WHITE)
 for n in 2:
  button("spawn"+str(n),Rect2(start+(sw+7.)*n,base,sw,62),["В воздухе","С земли"][n],int(game.on_ground)==n,20)
 line(Vector2(x,vertical-132),Vector2(w-x,vertical-132),Color("ffffff2c"),1.)
 _modes(x,vertical-109.,span)

func osd(s:String,x:float,y:float,pt:int,c:=WHITE,align:=0):
 var width:=B.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x
 var p:=Vector2(roundf(x-align*width*.5),roundf(y))
 draw_string_outline(B,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,5,Color("0b1213bb"))
 draw_string(B,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,c)

func mark_vehicles():
 var priority:float=1.e7
 var off:=0
 var on_screen:=false
 for i in game.convoy.cars.size():
  if game.convoy.burnt[i]:continue
  var car=game.convoy.cars[i]
  var pos:Vector3=car.position+Vector3.UP*car.bounds.y*.57
  var meters:float=pos.distance_to(game.quad.position)
  var local:Vector3=game.pov.to_local(pos)
  if meters<priority:
   priority=meters
   off=1 if local.x>=0 else -1
  if game.pov.is_position_behind(pos):continue
  var pt:Vector2=game.pov.unproject_position(pos)/scale_ui
  # The lens affects the scene but not this canvas.
  var center:=Vector2(w,h)*.5
  var delta:Vector2=pt-center
  var warp:float=game.settings.lens
  var norm:=delta/Vector2(w,h)
  pt=center+delta*(1.+warp)/(1.+warp*2.*norm.length_squared())
  if not Rect2(40,70,w-80,h-110).has_point(pt):continue
  on_screen=true
  if meters<7.:continue
  var r:=clampf(970./meters,12.,52.)
  brackets(pt,r,Color("19211ed9"),4.)
  brackets(pt,r,Color("ffb849"),2.)
  if game.mission!=3 or i==0 or game.convoy.burnt[0]:
   var speed:=roundi(game.convoy.speed[i]*3.6)
   var tag:="%d м"%roundi(meters)
   if speed>0:tag+="   •   %d км/ч"%speed
   osd(tag,clampf(pt.x,110,w-110),pt.y-r-8,17,LIME,1)
 if not on_screen and off:
  var p:=Vector2(w*.5+off*188,h*.5)
  draw_colored_polygon(PackedVector2Array([p+Vector2(off*14,0),p+Vector2(-off*5,10),p+Vector2(-off*5,-10)]),LIME)
  osd("ЦЕЛЬ",p.x,p.y-22,17,LIME,1)

func flight():
 hud.draw(self)

func camera_cut():
 if game.mode=="down":
  var hits:int=game.last_hits
  var left_count:int=game.scouts.total-game.scouts.eliminated
  var message:String="ПОРАЖЕНО    +%d"%hits if hits else game.reason
  osd(message,w*.5,78,26,LIME if hits else WHITE,1)
  osd("Осталось   %d  /  %d"%[left_count,game.scouts.total],w*.5,111,20,WHITE,1)
  button("skip",Rect2(w-260-ox,h-134,184,58),"Дальше",false,19)
  return
 if game.mode=="impact":
  draw_rect(Rect2(0,0,w,h),Color("0e131754"))
  osd("Visible",w*.5,h*.5-8,34,WHITE,1)
  osd("NO IMAGE",w*.5,h*.5+33,34,WHITE,1)
  return
 for dx in [-1,1]:
  for dy in [-1,1]:
   var p:=Vector2(w*.5+dx*(w*.5-64-ox),h*.5+dy*(h*.5-48))
   line(p,p-Vector2(dx*39,0),WHITE,2.)
   line(p,p-Vector2(0,dy*30),WHITE,2.)
 draw_circle(Vector2(102+ox,84),7,Color("ff5645"))
 osd("ПОВТОР",121+ox,91,20)
 osd("ДРОН НАБЛЮДЕНИЯ",w-100-ox,91,18,WHITE,2)
 if game.mode=="replay":
  var rem:float=game.replay.duration-game.replay.elapsed
  var frac:float=game.replay.elapsed/maxf(.001,game.replay.duration)
  osd("−%.1f с"%rem,w*.5,90,22,LIME,1)
  var start:=Vector2(w*.5-143,110)
  line(start,start+Vector2(286,0),Color("191d1ecc"),5.)
  line(start,start+Vector2(286*frac,0),LIME,4.)
  var name_drone:String=game.drone_name
  osd(name_drone+"    •    %d км/ч"%roundi(game.replay.airspeed*3.6),100+ox,h-87,19)
 elif game.impact_time>.35:
  panel(Rect2(w*.5-185,h-123,370,60),GLASS,4)
  label("ЦЕЛЬ УНИЧТОЖЕНА",w*.5,h-84,24,LIME,B,1)
  if game.mission<0:osd("СЧЁТ   %d"%game.destroyed,100+ox,h-87,21)
 var skip_label:="К взрыву" if game.mode=="replay" else "Дальше"
 button("skip",Rect2(w-276-ox,h-132,180,60),skip_label,false,19)
 if game.mission<0:button("home",Rect2(92+ox,115,126,49),"В меню",false,17)

func debrief():
 draw_texture_rect(fade,Rect2(0,0,w,h),false)
 var x:=64.+ox
 var y:=h*.5-210.
 if game.mission==game.SEARCH:
  label("ПЕШИЙ РЕЖИМ" if game.foot_active else "ПОИСК ПЕХОТЫ",x,y,20,LIME)
  var all_down:bool=game.scouts.eliminated==game.scouts.total
  label("Все цели поражены" if all_down else "Все бойцы найдены",x,y+68,45)
  label("Найдено  %d    •    Поражено  %d    •    Вылетов  %d"%[game.scouts.found,game.scouts.eliminated,game.launches],x,y+121,22,WHITE,R)
  label("Время    %.1f с       Пройдено    %.0f м"%[game.total_time,game.total_path],x,y+174,20,MUTED)
  button("repeat",Rect2(x,y+226,375,70),"Ещё раз",true,23)
  button("home",Rect2(x,y+312,375,59),"В меню",false,21)
  return
 var multi:bool=game.mission==3 and game.convoy.remaining()>0
 var free:bool=game.mission<0
 label("ИТОГ ВЫЛЕТА",x,y,20,LIME)
 label("Первая цель" if multi else "Цель уничтожена" if free else "Задание выполнено",x-2,y+71,46,WHITE)
 var destroyed:String=game.convoy.NAMES[game.convoy.type_id[game.hit_index]]
 if multi:destroyed+=" уничтожен. Осталась одна машина."
 elif game.mission==3:destroyed="Обе машины уничтожены."
 else:destroyed+=" уничтожен."
 label(destroyed,x,y+121,22,WHITE,R)
 label("Время    %.1f с       Пройдено    %.0f м"%[game.total_time,game.total_path],x,y+174,20,MUTED)
 var next:="Новый вылет" if free else "Следующий вылет" if multi else "К выбору задания" if game.mission==3 else "Следующее задание"
 button("next",Rect2(x,y+226,375,70),next,true,23)
 button("repeat",Rect2(x,y+312,375,59),"Повторить",false,21)
 if multi or game.mission!=3:
  button("home",Rect2(x,y+387,375,59),"В меню",false,21)

func foot_menu():
 var down:bool=game.mode=="dead"
 var c:=Vector2(w*.5,h*.5)
 draw_rect(Rect2(0,0,w,h),Color("180d10bc") if down else Color("040a0db0"))
 panel(Rect2(c-Vector2(268,208),Vector2(536,416)),Color("111b1bf7"),18,Color("ffffff38"))
 label("Боец ранен" if down else "Пауза",c.x,c.y-145,37,WHITE,I,1)
 label("Пеший режим    •    Поражено %d из %d"%[game.scouts.eliminated,game.scouts.total],c.x,c.y-102,20,MUTED,R,1)
 button("respawn" if down else "resume",Rect2(c.x-222,c.y-63,444,66),"Вернуться в медпункт" if down else "Продолжить",true)
 if down:button("foot",Rect2(c.x-222,c.y+20,444,60),"Начать заново")
 else:button("settings",Rect2(c.x-222,c.y+20,444,60),"Настройки")
 button("home",Rect2(c.x-222,c.y+98,444,60),"В меню")

func menu():
 var paused:bool=game.mode=="pause"
 draw_rect(Rect2(0,0,w,h),Color("04101aa1") if paused else Color("03090ef6"))
 var x:float=w*.5-252
 var y:float=h*.5-208
 panel(Rect2(x,y,504,416),Color("171e1bf7"),24,Color("ffffff38"))
 if not paused and game.kvn:label("Visible   NO IMAGE",x+252,y-35,31,WHITE,R,1)
 var search:bool=game.mission==game.SEARCH
 var success:bool=search and not paused and game.last_hits>0
 var title:String="Пауза" if paused else ("Поражено   +%d"%game.last_hits if success else game.reason)
 label(title,x+252,y+66,34,LIME if success else WHITE,I,1)
 if paused:
  var name_mode:String=game.TITLES[game.mission] if game.mission>=0 else ("Поиск пехоты" if game.mission==game.SEARCH else "Бесконечный бой")
  if game.foot_active:name_mode="Вылет бойца"
  label(name_mode+"    /    "+(game.drone_name),x+252,y+105,21,MUTED,R,1)
  if game.mission==-1:label("Счёт   %d     •     Рекорд   %d"%[game.destroyed,game.record],x+252,y+399,18,LIME,B,1)
 else:
  if search:
   label("Поражено   %d / %d    •    Осталось   %d"%[game.scouts.eliminated,game.scouts.total,game.scouts.total-game.scouts.eliminated],x+252,y+105,20,MUTED,R,1)
  else:
   label("%d с   •   %.0f м пути   •   Макс. %d км/ч"%[int(game.flight_seconds),game.distance_flown,roundi(game.peak_speed*3.6)],x+252,y+105,19,MUTED,R,1)
 if game.mission==-1 and not paused:label("Новый вылет через %d с   •   Счёт %d"%[ceili(game.relaunch),game.destroyed],x+252,y+399,18,LIME,B,1)
 var again:="Следующий вылет" if search else "Ещё раз"
 button("resume" if paused else "start",Rect2(x+36,y+137,432,66),"Продолжить" if paused else again,true)
 if game.foot_active:button("restart",Rect2(x+36,y+223,432,62),"Вернуться к бойцу")
 else:button("settings",Rect2(x+36,y+223,432,62),"Настройки")
 if search and game.scouts.found==game.scouts.total:
  button("search_result",Rect2(x+36,y+305,238,62),"Итоги поиска",false,20)
  button("home",Rect2(x+285,y+305,183,62),"В меню",false,20)
 else:button("home",Rect2(x+36,y+305,432,62),"К выбору дрона")
 if search:
  label("Вылет  %d   •   Найдено  %d / %d"%[game.launches,game.scouts.found,game.scouts.total],x+252,y+399,18,LIME,B,1)

func settings():
 draw_rect(Rect2(0,0,w,h),Color("030d16bc"))
 var x:=w*.5-452
 var y:=h*.5-327
 panel(Rect2(x,y,904,654),Color("171e1bfa"),24,Color("ffffff30"))
 label("Настройки",x+42,y+63,37,WHITE,I)
 label(game.drone_name,x+271,y+61,24,LIME,I)
 icon("close",Vector2(x+839,y+52))
 for i in 4:
  button("tab"+str(i),Rect2(x+42+207*i,y+96,199,56),["Полёт","Камера","Стики","Игра"][i],tab==i,21)
 if tab==3:
  label("Лимит FPS",x+43,y+208,22)
  label("Графика",x+43,y+284,22)
  for i in 4:
   var fps:int=[30,60,90,120][i]
   button("fps"+str(fps),Rect2(x+264+151*i,y+173,144,55),str(fps),int(game.settings.fps)==fps,21)
  for i in 5:
   button("quality"+str(i),Rect2(x+263+121*i,y+250,114,55),["Низкая","Средняя","Высокая","Ультра","4K"][i],game.quality==i,18)
  label("Счётчик FPS",x+43,y+453,20)
  button("counter",Rect2(x+187,y+418,162,55),"Показан" if game.settings.counter else "Скрыт",game.settings.counter,18)
  label("Метки машин и счёт",x+406,y+453,20)
  button("markers",Rect2(x+671,y+418,191,55),"Показаны" if game.settings.markers else "Скрыты",game.settings.markers,18)
  var note:="4K  •  Рендер 3840 × 2160. Если FPS падает, выбери «Высокая»." if game.quality==4 else "Режим 4K повышает нагрузку на телефон. Для плавной игры начни с «Высокой»."
  label(note,x+43,y+514,18,MUTED,R)
 if tab==1:
  if game.heavy:button("hud_switch",Rect2(x+527,y+23,241,53),"Приборы OSD",game.settings.vampire_osd,19)
  else:button("nose",Rect2(x+527,y+23,241,53),"Корпус в кадре",game.settings.nose,19)

 for i in SLIDERS[tab].size():
  var item=SLIDERS[tab][i]
  var val:float=game.settings[item[0]]
  var yy:float=y+(371 if tab==3 else 199+i*63 if tab==1 else 205+i*68)
  label(item[1],x+43,yy+7,21,WHITE,R)
  var percent:float=(val-item[2])/(item[3]-item[2])
  var a:=Vector2(x+321,yy)
  var b:=Vector2(x+739,yy)
  tracks[i]=Rect2(a.x-15,a.y-29,b.x-a.x+30,58)
  line(a,b,Color("445463"),6.)
  line(a,a.lerp(b,percent),LIME,6.)
  draw_circle(a.lerp(b,percent),12,WHITE,true,-1,true)
  var value:=str(roundi(val*(100 if item[5]=="%" else 1)))
  if item[0]=="boost":value="+"+value
  label(value+item[5],x+855,yy+7,21,LIME,B,2)
 button("defaults",Rect2(x+42,y+555,244,61),"Сбросить профиль",false,19)
 button("close_save",Rect2(x+616,y+555,245,61),"Готово",true)

func about():
 draw_rect(Rect2(0,0,w,h),Color("030d16ce"))
 var x:=w*.5-452
 var y:=(h-hud.bottom)*.5-310.
 panel(Rect2(x,y,904,620),Color("101c25fc"),20,Color("ffffff30"))
 label("Управление",x+42,y+63,37,WHITE,I)
 icon("close",Vector2(x+847,y+50))
 button("help_flight",Rect2(x+43,y+92,402,53),"Полёт",not help_foot,21)
 button("help_foot",Rect2(x+459,y+92,402,53),"Пеший режим",help_foot,21)
 var rows:=[
  ["Левый стик","Вверх и вниз меняют газ, в стороны поворачивают дрон."],
  ["Правый стик","Наклоняй дрон вперёд и назад или задавай крен."],
  ["Acro","Отпусти стики. Наклон и уровень газа сохранятся."],
  ["Старт в воздухе","Веди палец от текущего положения ручки газа."],
  ["ARM","Выключает и включает моторы. Газ сбрасывается."],
  ["Поиск","Для отметки ненадолго удерживай бойца в центре кадра."]]
 if help_foot:
  rows=[
   ["Движение","Слева двигай стик. Кнопка с бегущей фигурой включает бег."],
   ["Обзор","Веди пальцем по свободному месту справа."],
   ["Наклон","Коснись значка наклона ещё раз, чтобы выпрямиться."],
   ["Рюкзак","Открывает инвентарь и ставит игру на паузу."],
   ["Медпункт","Стой рядом с медиком, пока не заполнится полоска."],
   ["Запуск","Дрон стартует с рук. «К бойцу» вернёт тебя на место."]]
 for i in rows.size():
  var row_y:=y+191.+43.*i
  label(rows[i][0],x+43,row_y,20,LIME)
  label(rows[i][1],x+242,row_y,20,WHITE,R)
 line(Vector2(x+44,y+435),Vector2(x+860,y+435),Color("ffffff35"))
 label("FPV drone  /  NOOB   •   CC BY 4.0   •   Адаптация модели и текстур",x+44,y+472,18,WHITE)
 label("Vampire UAV  /  Karosio   •   CC BY-NC-SA 4.0   •   Адаптация FPV Forest",x+44,y+503,18,MUTED,R)
 button("author",Rect2(x+412,y+534,196,55),"Vampire ↗",false,19)
 button("credits",Rect2(x+43,y+534,355,55),"Автор и лицензия модели ↗",false,19)
 button("close_info",Rect2(x+620,y+534,240,55),"Понятно",true,20)

func _draw():
 buttons.clear()
 tracks.clear()
 scale_ui=minf(1.,size.x/1240.)
 w=size.x/scale_ui
 h=size.y/scale_ui
 ox=maxf(0.,(w-1280.)*.095)
 hud.adapt(self)
 radius=game.settings.radius
 var outer:=radius+19.
 var pad:=maxf(32.,hud.inset+11.)
 var px:=clampf(outer+pad+game.settings.offset_x,outer+maxf(hud.inset+3.,12.),maxf(outer+pad,w*.5-outer-242.))
 var py:=clampf(h-hud.bottom-outer-31.-game.settings.offset_y,outer+226.,h-hud.bottom-outer-30.)
 left_center=Vector2(px,py)
 right_center=Vector2(w-px,py)
 draw_set_transform(Vector2.ZERO,0,Vector2.ONE*scale_ui)
 if game.mode=="intro":intro()
 elif game.on_foot():
  if game.mode=="foot":foot_ui.draw(self,game.player)
 elif game.mode in ["replay","observer","impact","down"]:camera_cut()
 elif game.mode=="result":debrief()
 elif game.mode!="crash":flight()
 if game.workshop.opened:
  buttons.clear()
  game.workshop.draw(self)
 elif info:
  buttons.clear()
  about()
 elif game.in_settings:
  buttons.clear()
  settings()
 elif game.mode in ["crash","pause","dead"]:
  buttons.clear()
  if game.on_foot():foot_menu()
  else:menu()

func action(key:String):
 if game.workshop.opened or key=="store":
  release_sticks()
  game.workshop.handle(key,game)
  return
 if game.heavy and game.mode=="flight" and key in ["level","hover","drop","down_cam","route","cancel_nav","pad","map_go","map_close","map_zoom","map_full"]:
  game.lift.action(key)
  return
 if key.begins_with("mission"):
  game.describe(int(key.substr(7)))
  return
 if key.begins_with("fps"):
  game.settings.fps=float(key.substr(3))
  game.apply_settings()
  return
 if key.begins_with("quality"):
  game.settings.quality=float(key.substr(7))
  game.apply_settings()
  return
 if key.begins_with("tab"):
  tab=int(key.substr(3))
  release_sticks()
  return
 match key:
  "author":OS.shell_open("https://sketchfab.com/3d-models/vampire-uav-babayaga-f49e65781b32465c86841617e82fcae7")
  "vampire":game.select_profile(2)
  "route_map":
   if game.heavy and game.mode=="flight":game.lift.open_map()
  "hud_switch":
   if game.heavy:
    game.settings.vampire_osd=not game.settings.vampire_osd
    game.save()
    queue_redraw()
  "thermal":game.heat(not game.heat_on)
  "park":game.park()
  "kvn","fpv":game.select_drone(key=="kvn")
  "spawn0","spawn1":
   game.on_ground=key=="spawn1"
   game.save()
  "free":game.begin(-1)
  "search":game.begin(game.SEARCH)
  "foot":game.begin_foot()
  "respawn":game.respawn_player()
  "search_result":game.finish_search()
  "pod","pod_next":game.cycle_part(1)
  "pod_prev":game.cycle_part(-1)
  "arm":game.toggle_arm()
  "acro":
   tab=0
   game.toggle_settings()
  "markers":game.settings.markers=not game.settings.markers
  "start","restart":game.retry()
  "next":game.proceed()
  "skip":game.skip_view()
  "repeat":
   if game.foot_active:game.begin_foot()
   else:game.begin(game.mission)
  "counter":game.settings.counter=not game.settings.counter
  "nose":
   game.settings.nose=not game.settings.nose
   game.apply_settings()
  "home":game.intro()
  "pause":game.pause()
  "resume":game.resume()
  "settings","close_save":
   tab=0
   game.toggle_settings()
  "info","close_info":
   info=not info
   help_foot=false
   release_sticks()
  "help_foot","help_flight":help_foot=key=="help_foot"
  "credits":OS.shell_open("https://sketchfab.com/3d-models/fpv-drone-d23bd2c197314a7db5d9e24aba91eff6")
  "close":
   if info:info=false
   else:game.toggle_settings()
  "defaults":
   for key2 in game.DEFAULTS:game.settings[key2]=game.DEFAULTS[key2]
   game.apply_settings()

func touch(id:int,point:Vector2,phase:int):
 var pos:=point/scale_ui
 if game.mode=="foot":
  foot_ui.touch(self,game.player,id,pos,phase)
  return
 if phase==1:
  for key in buttons:
   if buttons[key].has_point(pos):
    fingers[id]=key
    if key=="chart":game.lift.point(pos)
    return
  if game.workshop.opened or (game.lift.map_visible and game.mode=="flight"):return
  if game.in_settings:
   for i in tracks:
    if tracks[i].has_point(pos):fingers[id]=i
  elif game.mode=="intro" and not info and not "spin" in fingers.values():
   fingers[id]="spin"
   last_drag=pos
  elif game.mode=="flight" and game.armed and not game.lift.flying:
   if (pos-left_center).abs()[(pos-left_center).abs().max_axis_index()]<radius+32 and not "left" in fingers.values():fingers[id]="left"
   if (pos-right_center).abs()[(pos-right_center).abs().max_axis_index()]<radius+32 and not "right" in fingers.values():fingers[id]="right"
 if not fingers.has(id):return
 var k=fingers[id]
 if phase==-1:
  fingers.erase(id)
  if k is int:return
  if k=="left":left.x=0.
  elif k=="right":right=Vector2.ZERO
  elif buttons.has(k) and buttons[k].has_point(pos):action(k)
  return
 if k is String and k=="chart":
  if game.lift.map_box.has_point(pos):game.lift.point(pos)
 elif k is int:
  if not tracks.has(k):return
  var s=SLIDERS[tab][k]
  var t:=clampf((pos.x-tracks[k].position.x-15.)/(tracks[k].size.x-30.),0,1)
  game.settings[s[0]]=snappedf(lerpf(s[2],s[3],t),s[4])
  game.apply_settings()
 elif k=="spin":
  game.view_spin+=(pos.x-last_drag.x)*.34
  game.view_pitch=clampf(game.view_pitch+(pos.y-last_drag.y)*.17,-55.,52.)
  last_drag=pos
 elif k=="left":
  if phase==1:
   gas_origin=pos.y
   latched=left.y
   relative_control=(game.foot_active or not game.on_ground) or absf(left.y-.5+(pos.y-left_center.y)/(2.*radius))<.14
  left.x=axis((pos.x-left_center.x)/radius)
  var change:float=(gas_origin-pos.y)/(2.*radius)
  if game.foot_active or not game.on_ground:
   # Плавная регулировка около текущего значения без потери полного диапазона.
   change*=lerpf(.23,1.,smoothstep(.0,.54,absf(change)))
  left.y=clampf(latched+change if relative_control else .5-(pos.y-left_center.y)/(2.*radius),0.,1.)
 elif k=="right":
  var v:Vector2=((pos-right_center)/radius).clampf(-1.,1.)
  right=Vector2(axis(v.x),axis(-v.y))

func axis(v:float)->float:
 var dead:float=game.settings.dead
 return signf(v)*clampf((absf(v)-dead)/(1.-dead),0,1)

func _input(e):
 if game.mode=="foot":
  if e is InputEventKey:
   game.player.key_event(e)
   return
  if e is InputEventMouse and game.player.mouse_event(e):return
 if game.mode=="dead" and e is InputEventKey and e.pressed and e.keycode in [KEY_SPACE,KEY_ENTER,KEY_R]:
  game.respawn_player()
  return
 if e is InputEventScreenTouch:
  if e.canceled: release_sticks()
  else: touch(e.index,e.position,1 if e.pressed else -1)
 elif e is InputEventScreenDrag:touch(e.index,e.position,0)
 elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
  mouse_down=e.pressed
  touch(-1,e.position,1 if e.pressed else -1)
 elif e is InputEventMouseMotion and mouse_down:touch(-1,e.position,0)
 elif e is InputEventKey and e.pressed and not e.echo:
  if e.keycode==KEY_ESCAPE:
   if info:info=false
   else:game.back()
  elif not game.in_settings and not info and not game.workshop.opened:
   if game.mode=="flight" and game.lift.map_visible:
    if e.keycode in [KEY_SPACE,KEY_ENTER]:game.pause()
    return
   if e.keycode==KEY_R:game.retry()
   if e.keycode in [KEY_SPACE,KEY_ENTER]:
    if game.mode=="flight":game.pause()
    elif game.mode=="pause":game.resume()
    elif game.mode=="result":game.proceed()
    elif game.mode in ["replay","observer","down"]:game.skip_view()
    elif game.mode!="impact":game.retry()
   if e.keycode==KEY_TAB:game.toggle_settings()

func sample_keys(dt:float):
 if not game.armed or game.lift.map_visible or game.lift.flying:return
 if not "left" in fingers.values():
  var gas:=int(Input.is_physical_key_pressed(KEY_W))-int(Input.is_physical_key_pressed(KEY_S))
  left.y=clampf(left.y+gas*dt*.48,0.,1.)
  left.x=(int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A)))*.5
 if not "right" in fingers.values():
  right.x=(int(Input.is_physical_key_pressed(KEY_RIGHT))-int(Input.is_physical_key_pressed(KEY_LEFT)))*.45
  right.y=(int(Input.is_physical_key_pressed(KEY_UP))-int(Input.is_physical_key_pressed(KEY_DOWN)))*.45
