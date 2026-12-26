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
 label("FPV",x+56,y,32,WHITE)
 line(Vector2(x+126,y-27),Vector2(x+126,y+1),LIGHT,2.)
 label("ЛЕСНОЙ ФРОНТ",x+144,y-2,24,WHITE)

func brackets(c:Vector2,d:float,tone:Color,thick:float=2.):
 for dx in [-1,1]:
  for dy in [-1,1]:
   var p:=c+Vector2(dx,dy)*d
   line(p,p-Vector2(dx*d*.45,0),tone,thick)
   line(p,p-Vector2(0,dy*d*.45),tone,thick)

func intro():
 draw_texture_rect(fade,Rect2(0,0,w,h),false)
 var x=62.+ox
 brand(x,73.)
 icon("info",Vector2(w-156-ox,58))
 icon("settings",Vector2(w-84-ox,58))
 var id:int=game.selected
 var y:=h*.5-209.
 draw_rect(Rect2(x,y-17,6,20),LIME)
 label("ОПЕРАЦИЯ   %02d   /   04"%(id+1),x+19,y,19,LIME)
 if game.completed&(1<<id):
  label("ВЫПОЛНЕНО",x+252,y,17,Color("d4ecaf"))
 label(game.TITLES[id],x-3,y+75,56)
 label(game.TASKS[id],x,y+118,23,WHITE,R)
 for i in 4:
  var rc:=Rect2(x+110*i,y+150,100,54)
  button("mission"+str(i),rc,"%02d"%(i+1),i==id,21)
  if game.completed & (1<<i):
   draw_circle(rc.end-Vector2(11,11),3,DARK if i==id else LIME)
 label("ВЫБОР ДРОНА",x,y+262,17,MUTED)
 for i in 2:
  var chosen:bool=(i==int(game.kvn))
  var rc:=Rect2(x+220*i,y+282,210,68)
  var key:String=["fpv","kvn"][i]
  buttons[key]=rc
  panel(rc,Color("423a23ec") if chosen else Color("101913bf"),5,LIME if chosen else Color("ffffff59"))
  var dot:=rc.position+Vector2(29,34)
  circle(dot,9,LIME if chosen else MUTED)
  if chosen:draw_circle(dot,4.7,LIME,true,-1,true)
  label(["FPV 40″","КВН"][i],dot.x+25,dot.y+8,24,LIME if chosen else WHITE)
 label("Князь Вандал Новгородский   •   1 500 м" if game.kvn else "Радиосвязь   •   Тяжёлый дрон",x+1,y+384,20,MUTED,R)
 button("start",Rect2(x,y+429,130,72),"Задание",false,20)
 button("free",Rect2(x+140,y+429,198,72),"Бесконечный бой",false,19)
 button("search",Rect2(x+348,y+429,177,72),"Поиск пехоты",false,20)
 button("foot",Rect2(x+535,y+429,180,72),"Пеший режим",true,20)
 var hx:=w-451.-ox
 label("ПОДВЕСКА",hx+4,y+339,16,WHITE)
 button("pod_prev",Rect2(hx,y+351,59,61),"‹",false,34)
 button("pod_next",Rect2(hx+327,y+351,59,61),"›",false,34)
 button("pod",Rect2(hx+64,y+351,258,61),game.SKINS[game.skin],false,18)
 draw_rect(Rect2(hx+66,y+407,254,3),[Color("6ddde0"),Color("ffc652"),Color("ff693a")][game.skin])
 if game.record>0:label("Рекорд за серию   %d"%game.record,x+2,y+536,18,MUTED)

 var bar:=Rect2(w-451-ox,y+434,386,62)
 panel(bar,Color("111910ce"),6,Color("ffffff55"))
 label("СТАРТ",bar.position.x+22,bar.position.y+38,16,MUTED)
 for n in 2:
  var part:=Rect2(bar.position.x+90+145*n,bar.position.y+5,141,52)
  button("spawn"+str(n),part,["В воздухе","С земли"][n],int(game.on_ground)==n,18)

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
  var name_drone:="КВН" if game.kvn else "FPV 40″"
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
  label(name_mode+"    /    "+("КВН" if game.kvn else "FPV 40″"),x+252,y+105,21,MUTED,R,1)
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
 label("КВН" if game.kvn else "FPV 40″",x+271,y+61,24,LIME,I)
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
  button("nose",Rect2(x+527,y+23,241,53),"Корпус в кадре",game.settings.nose,19)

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
 draw_rect(Rect2(0,0,w,h),Color("030d16c5"))
 var x:=w*.5-430
 var y:=h*.5-305
 panel(Rect2(x,y,860,610),Color("101c25fc"),24,Color("ffffff30"))
 label("Как летать",x+42,y+66,38,WHITE,I)
 icon("close",Vector2(x+795,y+52))
 var rows=["Левый стик   •   Газ вверх и вниз, рыскание в стороны.","Правый стик   •   Тангаж вверх и вниз, крен в стороны.","Отпусти газ — он останется на выбранном уровне.","В заданиях веди палец от текущего положения стика.","В Acro наклон сохраняется. Стартуй с земли или в воздухе.","Для поиска держи бойца в центре кадра до отметки."]
 for i in rows.size():label(rows[i],x+44,y+128+i*43,22,LIME if i<2 else WHITE,R)
 line(Vector2(x+44,y+387),Vector2(x+816,y+387),Color("ffffff35"))
 label("FPV drone  /  NOOB   •   CC BY 4.0",x+44,y+431,21,WHITE)
 label("Адаптация для игры, оптимизация сетки и текстур",x+44,y+465,19,MUTED,R)
 label("Окружение  /  Poly Haven    •    Godot Engine    •    Noto Sans Display",x+44,y+500,18,MUTED,R)
 button("credits",Rect2(x+43,y+527,351,55),"Автор и лицензия модели ↗",false,19)
 button("close_info",Rect2(x+576,y+527,240,55),"Понятно",true,20)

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
 if info:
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
  "kvn","fpv":game.select_drone(key=="kvn")
  "spawn0","spawn1":
   game.on_ground=key=="spawn1"
   game.save()
  "free":game.begin(-1)
  "search":game.begin(game.SEARCH)
  "foot":game.begin_foot()
  "respawn":game.respawn_player()
  "search_result":game.finish_search()
  "pod","pod_next":game.choose_skin(game.skin+1)
  "pod_prev":game.choose_skin(game.skin-1)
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
  "info","close_info":info=not info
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
    return
  if game.in_settings:
   for i in tracks:
    if tracks[i].has_point(pos):fingers[id]=i
  elif game.mode=="intro" and not info and not "spin" in fingers.values():
   fingers[id]="spin"
   last_drag=pos
  elif game.mode=="flight" and game.armed:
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
 if k is int:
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
  elif not game.in_settings and not info:
   if e.keycode==KEY_R:game.retry()
   if e.keycode in [KEY_SPACE,KEY_ENTER]:
    if game.mode=="flight":game.pause()
    elif game.mode=="pause":game.resume()
    elif game.mode=="result":game.proceed()
    elif game.mode in ["replay","observer","down"]:game.skip_view()
    elif game.mode!="impact":game.retry()
   if e.keycode==KEY_TAB:game.toggle_settings()

func sample_keys(dt:float):
 if not game.armed:return
 if not "left" in fingers.values():
  var gas:=int(Input.is_physical_key_pressed(KEY_W))-int(Input.is_physical_key_pressed(KEY_S))
  left.y=clampf(left.y+gas*dt*.48,0.,1.)
  left.x=(int(Input.is_physical_key_pressed(KEY_D))-int(Input.is_physical_key_pressed(KEY_A)))*.5
 if not "right" in fingers.values():
  right.x=(int(Input.is_physical_key_pressed(KEY_RIGHT))-int(Input.is_physical_key_pressed(KEY_LEFT)))*.45
  right.y=(int(Input.is_physical_key_pressed(KEY_UP))-int(Input.is_physical_key_pressed(KEY_DOWN)))*.45
