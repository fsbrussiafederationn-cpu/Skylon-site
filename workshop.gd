extends RefCounted
## Локальный магазин. Все покупки многоразовые, валюту можно получить только в игре.
const FILE:="user://workshop.cfg"
const LENGTH:=[1500,2000,4000,10000,50000]
const TITLES:=["Штатная","Катушка 2 км","Катушка 4 км","Катушка 10 км","Катушка 50 км","Опоры","Тепловизор","Тепловизор 4K","Маршрут"]
const PRICE:=[0,150,300,550,1100,250,450,1250,750]
const TABS:=["КВН","Vampire","Matrice 4T","ROI"]
const HINT:=[
 "Стандартная катушка на 1,5 км.",
 "Запас нити на весь пройденный путь.",
 "Запас нити на весь пройденный путь.",
 "Длина нити учитывает повороты и высоту.",
 "Нить расходуется и на обратном пути.",
 "Мягкая посадка и стоянка с работающей камерой.",
 "Переключение между цветной и тепловой камерой.",
 "Тепловой режим в UHD. Повышенная нагрузка.",
 "Автоматический перелёт к точке на карте игры."]
const MINT=Color("89e9c8")
const MUTED=Color("a7babc")
var opened:=false
var page:=0
var item:=1
var credits:=1000
var owned:=[0]
var spool:=0
var thermal:=0
var legs:=false
var nav:=false
var note:=""
var remaining:float:
 get:return LENGTH[spool]

func read():
 var cfg:=ConfigFile.new()
 if cfg.load(FILE)!=OK:return
 var c=cfg.get_value("shop","credits",1000)
 if c is int:credits=clampi(c,0,99999999)
 owned=[0]
 for i in range(1,PRICE.size()):
  if cfg.get_value("shop","item"+str(i),false)==true:owned.append(i)
 var line=cfg.get_value("shop","spool",0)
 spool=line if line is int and line in owned and line in range(5) else 0
 var cam=cfg.get_value("shop","thermal",0)
 thermal=cam if cam is int and cam in owned and cam in [6,7] else 0
 legs=5 in owned and cfg.get_value("shop","legs",false)==true
 nav=8 in owned and cfg.get_value("shop","nav",false)==true

func write()->bool:
 var c:=ConfigFile.new()
 for id in owned:c.set_value("shop","item"+str(id),true)
 for key in ["credits","spool","thermal","legs","nav"]:c.set_value("shop",key,get(key))
 return c.save(FILE)==OK

func earn(points:int):
 if points<=0:return
 credits=mini(99999999,credits+points)
 write()

func equipped(i:int)->bool:
 return i==spool or (i==5 and legs) or (i in [6,7] and thermal==i) or (i==8 and nav)

func mount(i:int)->bool:
 if i<0 or i>=PRICE.size():return false
 var fresh:=i not in owned
 if fresh:
  if credits<PRICE[i]:
   note="Нужно ещё %d кр."%(PRICE[i]-credits)
   return false
  owned.append(i)
  credits-=PRICE[i]
 var on:=not equipped(i)
 if i<5:spool=i
 elif i==5:legs=on
 elif i==8:nav=on
 else:thermal=i if on else 0
 note="Куплено и установлено" if fresh else ("Установлено" if equipped(i) else "Снято")
 if not write():note="Не удалось сохранить покупку"
 return true

func show_page(index:int):
 page=clampi(index,0,3)
 item=spool if page==0 else 8
 note=""
 opened=true

func handle(k:String,g):
 if k=="store":
  show_page(maxi(0,g.drone_id-1))
 elif k=="hangar":opened=false
 elif k.begins_with("shop_"):show_page(int(k.substr(5)))
 elif k.begins_with("part_"):
  item=int(k.substr(5))
  note=""
 elif k=="fit" and (page==0 or (page==1 and g.airframes.available(2))):
  mount(item)
  g.refresh_parts()
 elif k=="use_drone":
  if g.select_profile(page+1):opened=false

func draw(u):
 var mid:=Vector2(u.w,u.h-u.hud.bottom)*.5
 var x:=mid.x-554.
 var y:=mid.y-309.
 var gold:Color=u.LIME
 var white:Color=u.WHITE
 u.draw_rect(Rect2(0,0,u.w,u.h),Color("051012e8"))
 u.panel(Rect2(x,y,1108,618),Color("101c20fc"),15,Color("66777780"))
 u.label("Мастерская",x+32,y+61,39,white,u.I)
 u.label("БАЛАНС",x+853,y+30,14,MUTED,u.B,2)
 u.label("%d кр."%credits,x+853,y+62,28,gold,u.B,2)
 u.button("hangar",Rect2(x+885,y+18,191,56),"В ангар",false,21)
 for i in TABS.size():
  u.button("shop_"+str(i),Rect2(x+32+i*263,y+96,254,58),TABS[i],i==page,21)
 var live:bool=u.game.airframes.available(page+1)
 if page==0:
  for i in 8:
   var rect:=Rect2(x+32+(i%2)*318,y+181+int(i/2)*83,307,74)
   var a:=rect.position
   u.buttons["part_"+str(i)]=rect
   u.panel(rect,Color("393223") if i==item else Color("1c2b30"),6,gold if i==item else Color("4c6267"))
   u.label(TITLES[i],a.x+16,a.y+31,22)
   u.label("Установлено" if equipped(i) else ("На складе" if i in owned else "%d кр."%PRICE[i]),a.x+16,a.y+56,17,MINT if i in owned else gold)
   if equipped(i):u.draw_circle(a+Vector2(279,37),6,MINT,true,-1,true)
  u.line(Vector2(x+32,y+524),Vector2(x+1075,y+524),Color("465257"),1.)
  u.label("Техника  +120 кр.     /     Цель в деревне  +60 кр.",x+32,y+575,20,MUTED)
 else:
  u.label(["","Баба Яга  /  Vampire","DJI Matrice 4T","FPV  /  ROI"][page],x+34,y+227,34,white,u.I)
  u.label("В ангаре" if live else "ОЖИДАЕТ ОРИГИНАЛОВ",x+35,y+275,19,MINT if live else gold)
  if page==1:
   u.label("Подвеска   ·   0–4 шт. или одна ТМ-64",x+34,y+326,22)
   u.label("Пополнение в лагере на площадке H за 10 секунд.",x+34,y+367,21,MUTED,u.R)
  elif page==2:
   u.label("Интерфейс DJI Pilot 2 сверяется с руководством DJI.",x+34,y+326,21,MUTED,u.R)
  else:u.label("Нужно уточнить производителя и версию аппарата.",x+34,y+326,21,MUTED,u.R)
  if not live:
   u.label("Нет полного комплекта из модели, звука и OSD.",x+34,y+443,21,white)
   u.label("До проверки файлов полёт и покупки недоступны.",x+34,y+477,20,MUTED,u.R)
 if page<=1:
  var left:=x+684.
  u.panel(Rect2(left,y+181,392,323),Color("0a1417"),9,Color("324749"))
  u.label("ОСНАЩЕНИЕ   /   "+TABS[page],left+22,y+219,16,MUTED)
  u.label(TITLES[item],left+22,y+264,28,white)
  var row:=""
  var baseline:=y+302.
  for word in HINT[item].split(" "):
   if u.R.get_string_size(row+word,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x>343.:
    u.label(row,left+22,baseline,20,MUTED,u.R)
    baseline+=27
    row=""
   row+=word+" "
  u.label(row,left+22,baseline,20,MUTED,u.R)
  if note:u.label(note,left+22,y+396,18,MINT if item in owned else gold)
  if live:
   var txt:="Купить   ·   %d кр."%PRICE[item] if item not in owned else ("Снять" if equipped(item) and item>=5 else "Установить")
   if equipped(item) and item<5:u.label("Установлено",left+22,y+457,23,MINT)
   else:u.button("fit",Rect2(left+22,y+415,348,63),txt,true,22)
  else:u.label("%d кр.    /    Недоступно"%PRICE[item],left+22,y+454,22,MUTED)
 if live:u.button("use_drone",Rect2(x+684,y+541,392,57),"Выбрать "+TABS[page],true,21)
