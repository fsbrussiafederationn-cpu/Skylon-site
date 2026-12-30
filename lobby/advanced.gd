extends RefCounted
## Device panel reuses the lobby's drawing, sound and touch target registry.
const Governor=preload("res://systems/governor.gd")
const Graphics=preload("res://flight/graphics.gd")
const TABS:=["НАГРУЗКА","УПРАВЛЕНИЕ","КНОПКИ"]
const SWITCHES:=["thermal_guard","adaptive","show_chart","gyro","pad_enabled","show_state"]
const LABELS:=["Защита от нагрева","Автонастройка FPS","График нагрузки","Управление наклоном","Геймпад","Состояние самолёта"]
const LEVELS:=["shadow_detail","detail_clouds","view_detail","foliage_detail"]
const DETAILS:=["Тени","Облака","Дальность","Растительность"]
const VALUES:=[["Авто","Выкл","1024","1536","2048"],["Авто","Низко","Средне","Высоко","Макс."],["Авто","6,6 км","10,5 км","16 км","23 км"],["Авто","2,7 км","4,5 км","6,6 км","8,5 км"]]
const KEYS:=["stick","status","tag","flare","left","right","brake","throttle","pulse"]
const NAMES:=["Джойстик","Состояние","Пуск / Сброс","Ловушки","Влево","Вправо","Тормоз","Тяга","Пулемёт"]
const CYAN:=Color("96d7ee")
const LINE:=Color("5365798c")
var tab:=0
var item:=0
var note:=""
var until:=0

func draw(s,x:float,y:float):
    var l:=x+36.
    var r:=x+506.
    for i in TABS.size():
        s._btn(l+307*i,y+88,296,"adv_tab"+str(i),TABS[i],i==tab)
    match tab:
        0:_performance(s,l,r,y)
        1:_controls(s,l,r,y)
        2:_buttons(s,l,r,y)

func _toggle(s,x:float,y:float,i:int):
    var on:bool=s.game.get(SWITCHES[i])
    s.plate(Rect2(x,y,440,54),"adv_switch"+str(i))
    s.txt(x+18,y+34,LABELS[i],20)
    s.txt(x+293,y+34,"ВКЛ" if on else "ВЫКЛ",16,CYAN if on else s.SILVER,700,false,72,HORIZONTAL_ALIGNMENT_RIGHT)
    var bar:=Rect2(x+382,y+23,37,8)
    s.draw_rect(bar,CYAN if on else LINE)
    s.draw_circle(bar.get_center()+Vector2(15 if on else -15,0),10,CYAN if on else s.SILVER,true,-1,true)

func _step(s,x:float,y:float,id:String,label:String,value:String):
    s.txt(x,y+34,label,20)
    s._btn(x+212,y,59,"adv_"+id+"-","−")
    s.txt(x+273,y+34,value,19,CYAN,650,false,105,s.ALIGN)
    s._btn(x+381,y,59,"adv_"+id+"+","+")

func _performance(s,l:float,r:float,y:float):
    var g=s.game
    for i in Governor.PROFILES.size():
        var p:Array=Governor.PROFILES[i]
        var lit:bool=g.quality==p[1] and g.fps_cap==p[2]
        var x:=l+184*i
        s.plate(Rect2(x,y+161,174,70),"adv_preset"+str(i),lit)
        s.txt(x,y+191,p[0],19,s.GOLD if lit else s.WHITE,700,false,174,s.ALIGN)
        s.txt(x,y+215,"%s   /   %d FPS"%[Graphics.NAMES[p[1]],p[2]],16,s.SILVER,600,false,174,s.ALIGN)
    for i in 3:_toggle(s,l,y+250+i*62,i)
    for i in 4:
        var level:=clampi(int(g.get(LEVELS[i])),-1,3)
        _step(s,r,y+250+i*62,"detail"+str(i),DETAILS[i],VALUES[i][level+1])
    s.txt(l+1,y+455,"«Авто» привязывает настройку к профилю.",17,s.SILVER)
    s.txt(l+1,y+478,"При перегреве действует аварийный лимит.",17,s.SILVER)
    var perf=g.performance
    var state:String=Governor.THERMAL[perf.thermal] if perf.thermal>=0 else "Нет данных"
    var temp_color:Color=Color("ff946f") if perf.thermal>=2 else CYAN
    s.draw_line(Vector2(l,y+505),Vector2(r+440,y+505),LINE)
    var values:=[state,perf.reason if perf.reason!="" else "Нет ограничений","%s   /   до %d FPS"%[Graphics.NAMES[perf.grade],perf.limit]]
    for i in 3:
        s.txt(l+308*i,y+531,["НАГРЕВ","ОГРАНИЧЕНИЕ","В ПОЛЁТЕ"][i],15,s.SILVER)
        s.txt(l+308*i,y+558,values[i],20,temp_color if i==0 else s.WHITE,650)

func _controls(s,l:float,r:float,y:float):
    var g=s.game
    s.txt(l,y+184,"УСТРОЙСТВА И ПРИБОРЫ",17,s.GOLD)
    s.txt(r,y+184,"ЧУВСТВИТЕЛЬНОСТЬ",17,s.GOLD)
    for i in 3:_toggle(s,l,y+201+i*70,i+3)
    _step(s,l,y+411,"map","Мини-карта",["Выкл","6 км","15 км","60 км"][g.map_scale])
    _step(s,r,y+201,"look","Обзор пальцем",str(g.look_gain)+"%")
    _step(s,r,y+271,"gain","Наклон",str(g.sensor_gain)+"%")
    s.txt(r,y+366,"Удерживай телефон как в полёте и нажми",18,s.SILVER)
    s.txt(r,y+389,"кнопку, чтобы задать нейтральное положение.",18,s.SILVER)
    s._btn(r,y+411,440,"adv_zero","КАЛИБРОВКА",true)
    s.draw_line(Vector2(l,y+488),Vector2(r+440,y+488),LINE)
    var pads:=Input.get_connected_joypads()
    s.txt(l,y+525,"Геймпад не подключён" if pads.is_empty() else Input.get_joy_name(pads[0]),18,s.SILVER,600,false,440)
    if Time.get_ticks_msec()<until:s.txt(l,y+557,note,18,CYAN)
    s._btn(r+176,y+520,264,"adv_normal","ВЕРНУТЬ 100%")

func _buttons(s,l:float,r:float,y:float):
    var g=s.game
    for i in 3:
        s._btn(l+i*150,y+164,140,"adv_slot"+str(i),"Схема "+str(i+1),g.layout_slot==i)
    s._btn(r,y+164,440,"layout","ПЕРЕМЕСТИТЬ КНОПКИ",true)
    s.draw_line(Vector2(l,y+239),Vector2(r+440,y+239),LINE)
    s.txt(l,y+272,"ЭЛЕМЕНТ НА ЭКРАНЕ",17,s.GOLD)
    s.txt(r,y+272,NAMES[item].to_upper(),17,s.GOLD)
    for i in KEYS.size():
        s._btn(l+(i%2)*225,y+282+int(i/2.)*59,215,"adv_key"+str(i),NAMES[i],item==i)
    var key:String=KEYS[item]
    var scale_pct:=int(g.hud_scales.get(key,100))
    var opacity:=int(g.hud_opacity.get(key,100))
    _step(s,r,y+292,"scale","Размер",str(scale_pct)+"%")
    _step(s,r,y+357,"opacity","Непрозрачность",str(opacity)+"%")
    var center:=Vector2(r+116,y+483)
    var sample:=Vector2(152.,60.)*(scale_pct*.01)
    var paint:=Color(CYAN,opacity*.01)
    var rect:=Rect2(center-sample*.5,sample)
    s.draw_rect(rect,Color(CYAN,opacity*.0014))
    s.draw_rect(rect,paint,false,2,true)
    s.draw_string(s._font(640),Vector2(rect.position.x,center.y+7),NAMES[item],s.ALIGN,sample.x,roundi(19*scale_pct*.01),paint)
    s._btn(r+244,y+456,196,"adv_reset","СБРОСИТЬ")
    s.txt(r,y+560,"Сброс применяется только к выбранной кнопке.",16,s.SILVER)

func click(s,k:String):
    var g=s.game
    var action:=k.trim_prefix("adv_")
    var signum:=1 if action.ends_with("+") else -1
    var idx:=action.right(1).to_int()
    if action.begins_with("tab"):
        tab=clampi(idx,0,2)
        return
    if action.begins_with("key"):
        item=clampi(idx,0,KEYS.size()-1)
        return
    if action.begins_with("slot"):
        g.switch_layout(idx)
        return
    if action=="zero":
        note="Нейтральное положение задано" if g.calibrate() else "Данные датчиков недоступны"
        until=Time.get_ticks_msec()+4000
        return
    if action.begins_with("preset"):
        var p:Array=Governor.PROFILES[idx]
        g.quality=p[1]
        g.fps_cap=p[2]
        for key in LEVELS:g.set(key,-1)
        g.performance.reset_adaptive()
    elif action.begins_with("switch"):
        var key:String=SWITCHES[idx]
        g.set(key,not g.get(key))
        if key=="gyro" and g.gyro:g.calibrate()
        if key=="adaptive":g.performance.reset_adaptive()
    elif action.begins_with("detail"):
        var key:String=LEVELS[action.left(-1).right(1).to_int()]
        g.set(key,posmod(int(g.get(key))+1+signum,5)-1)
    elif action.begins_with("map"):
        g.map_scale=posmod(g.map_scale+signum,4)
    elif action.begins_with("look"):g.look_gain=clampi(g.look_gain+5*signum,25,200)
    elif action.begins_with("gain"):g.sensor_gain=clampi(g.sensor_gain+5*signum,25,200)
    elif action=="normal":
        g.look_gain=100
        g.sensor_gain=100
    else:
        var key:String=KEYS[item]
        if action=="reset":
            g.hud_scales.erase(key)
            g.hud_opacity.erase(key)
        elif action.begins_with("scale"):
            g.hud_scales[key]=clampi(int(g.hud_scales.get(key,100))+5*signum,80,125)
        elif action.begins_with("opacity"):
            g.hud_opacity[key]=clampi(int(g.hud_opacity.get(key,100))+5*signum,30,100)
    if tab==0:g.apply_options()
    if is_instance_valid(g.hud):g.hud._layout()
    g.save_state()
