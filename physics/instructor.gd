extends RefCounted
## Translates the existing judge's actual state to one gesture at a time.
## There is no flight-control override. Touch cues use the pilot's live layout.
const Course=preload("res://physics/syllabus.gd")
const Cues=preload("res://physics/instruction.gd")
const HOT:=Color("ffcf89")
const WARN:=Color("ffa498")
const WHITE:=Color("f1f6fc")
const DIM:=Color("c4d2e1")
const PAD:=Color("0a141ff7")
const GREEN:=Color("98e3cc")
const START_KEYS:=[KEY_A,KEY_D,KEY_UP,KEY_DOWN,KEY_LEFT,KEY_RIGHT,KEY_W,KEY_S,KEY_E,KEY_Q,KEY_B,KEY_SPACE]
var index:=0
var cue:=""
var message:=""
var reason:=""
var title:=""
var progress:=0.
var exam:=false
var waiting:=false
var review:=false
var settled:=false
var bad:=false
var _exercise:=0
var _next:=0.
var _stamp:=-1

func begin(a):
    var g=a.g
    _exercise=a._exercise
    title=Course.TITLES[_exercise]
    exam=a._last_request=="exam"
    waiting=a._last_request=="coach"
    review=false
    index=0
    cue=""
    reason=""
    settled=false
    bad=false
    _stamp=-1
    _next=0.
    update(a,0.,true)

func band(h)->Rect2:
    # Lane 2 is reserved in every saved and custom HUD, below cockpit gauges.
    var area:Rect2=h._reserved[2]
    var width:=minf(area.size.x,654.)
    return Rect2(roundf(area.get_center().x-width*.5),area.position.y,width,area.size.y)

func intercept(a,where:Vector2)->bool:
    var g=a.g
    var hud=g.hud
    if hud._buttons.tag.has_point(where):
        a._reset()
    elif hud._buttons.flare.has_point(where):
        if review:
            g.action("pause")
            if g.paused:
                g.screen.academy.open(g.screen,true)
                if not bad:g.screen.academy.tap(g.screen,"guide_next")
        else:
            a.choose("slow",1)
            g.save_state()
    elif band(hud).has_point(where):
        if waiting:
            waiting=false
            update(a,0.,true)
        else:
            g.action("pause")
            if g.paused:g.screen.academy.open(g.screen,true)
    else:return false
    return true

func hold(a)->bool:
    if review:
        if not a.g.hidden_ui:return true
        review=false
    if not waiting:return false
    if a.g.hidden_ui:
        waiting=false
        return false
    var g=a.g
    var h=g.hud
    var release:bool=h.stick.length()>.12 or absf(h.rudder)>.16 or h.brake or absf(g.throttle-float(a._checkpoint.throttle))>.01 or g.player.rotor.hold
    if not release:
        for key in START_KEYS:
            if Input.is_key_pressed(key):
                release=true
                break
    if release:
        waiting=false
        update(a,0.,true)
    else:h.queue_redraw()
    return waiting

func _show(g,stage:int,text:String,detail:String,gesture:String):
    index=clampi(stage,0,3)
    message=Cues.phrase(text,g.invert)
    reason=Cues.phrase(detail,g.invert)
    cue=gesture

func _step(g,stage:int,detail:String,gesture:String=""):
    _show(g,stage,Cues.LABEL[_exercise][stage],detail,gesture if gesture!="" else Cues.CUES[_exercise][stage])

func _finish(c):
    settled=true
    bad=c.failed
    cue=""
    message=c.result
    if bad:
        reason=Cues.CORRECT.get(c.result,"Нажми «Повтор». Начни с первой подсказки.")
        if c.result=="Вернись к горизонту":
            reason="Веди стик только вбок и не меняй сторону до 360°." if _exercise==9 else "Держи стик по вертикали. Доведи петлю до 360°."
    else:
        progress=1.
        index=3
        reason=c.bonus if c.bonus!="" else c.detail
        reason+="   /   «Повтор» вернёт к началу"

func update(a,dt:float,force:=false):
    var g=a.g
    var c=a._coach
    var p=g.player
    _next-=dt
    if _next>0. and _stamp==c.stamp and not force:return
    _next=.05
    if c.stamp!=_stamp:
        _stamp=c.stamp
    var settled_before:=settled
    settled=false
    bad=false
    progress=0.
    if c.finished or (c._hold>0. and _exercise!=5):
        if not settled_before and a._last_request=="coach":
            review=true
            g.hud.queue_redraw()
        _finish(c)
    elif _exercise in [6,7]:
        _landing(a,p)
    elif _exercise>=11:
        _rotor(g,c,p)
    else:
        _fixed(g,c,p)
    if exam and not settled:
        message=title+"   /   Самостоятельно"
        reason=c.guide if _exercise not in [6,7] else "Остановись на полосе"
        if _exercise==5:reason="%d с     %d очков"%[ceili(90.-c.time),c.total]
        cue=""
    elif waiting:
        reason="Коснись этой строки или начни движение"
    elif not settled:
        if _exercise not in [6,7] and g.altitude<150. and p.velocity.y< -4.:
            _show(g,index,"Мало высоты! Выровняй самолёт","«Повтор» вернёт на безопасную высоту","level")
            bad=true
        elif _exercise<11 and _exercise not in [6,7] and not p.acro:
            _show(g,index,"Включи «Пилотаж»","Кнопка вверху слева рядом с картой","acro")
        elif _exercise>=11 and p.rotor.manual:
            _show(g,index,"Нажми «Висение»","Вернись к стабилизации, чтобы пройти этот шаг","acro")
        elif g.hint=="Быстрое снижение":
            reason="Быстрое снижение! Подними нос перед касанием."
            bad=true

func _fixed(g,c,p):
    var k:=_exercise
    var kmh:=roundi(p.speed*3.6)
    var tilt:=roundi(rad_to_deg(p.roll))
    var nose:=roundi(rad_to_deg(asin(clampf(-p.basis.z.y,-1.,1.))))
    var arc:=roundi(rad_to_deg(absf(c._turns)))
    var brake:bool=g.hud.brake or Input.is_key_pressed(KEY_B)
    match k:
        1:
            if c.active==0 or (c._stage==0 and nose<80 and c._elapsed<1.6):
                _step(g,0,"Подними нос до 80°   /   сейчас %d°"%nose)
            elif c._stage==0 and g.throttle>.08:
                _step(g,1,"Нос %d°   /   правый ползунок до низа"%nose)
            elif c._stage==0:
                _step(g,2,"Жди остановки и движения назад   /   %d км/ч"%kmh)
            elif c._stage==1:
                _show(g,2,"Опусти нос, отпусти тормоз","Дай тягу 70% и дождись наклона носа вниз","push")
            else:
                _step(g,3,"Держи горизонт полсекунды   /   нос %d°"%nose,"pull_soft" if nose< -9 else "center")
        2:
            if c.active==0:
                if g.throttle>.08 or not brake:
                    _step(g,0,"Правый ползунок вниз, затем «Тормоз»","zero" if g.throttle>.08 else "brake")
                elif p.velocity.y>=-1.:
                    _show(g,0,"Удерживай тормоз, стик по центру","Жди начала снижения    ·    %d км/ч"%kmh,"brake")
                else:_step(g,1,"Наклон до 15–25°   /   крен %d°"%tilt)
            else:
                var left:bool=c._last_side>0
                var count:int=c._cycles
                var suggestion:="Стик влево" if left else "Стик вправо"
                _show(g,3 if count>=3 else 2,suggestion+" до крена 15–25°","Смены крена  %d / 4    ·    крен %d°    ·    держи тормоз"%[count,tilt],"left_soft" if left else "right_soft")
                progress=count*.25
        3:
            if c.active==0:
                if not brake or g.throttle<.81:
                    _step(g,0,"Сначала тяга вверх, затем держи тормоз","fast" if g.throttle<.81 else "brake")
                else:_step(g,1,"Правый палец оставь на тормозе")
            else:
                _step(g,1 if arc<88 else 2 if arc<335 else 3,"Оборот  %d° / 360°    ·    не уводи стик вбок"%arc,"pull" if arc<340 else "center")
                progress=arc/360.
        4:
            if c.active==0 and not p.stalled and (p.speed>p.takeoff_speed*.84 or p.velocity.y>=-3.):
                _step(g,0,"Дождись снижения   /   %d км/ч   ·   тяга 72%%"%kmh,"brake")
            elif c.active==0:
                _step(g,1,"Ползунок под стиком вправо, тормоз отпусти")
            elif c._spin_count==0:
                if brake:_show(g,2,"Отпусти тормоз и держи педаль","Виток  %d° / 360°"%arc,"right")
                elif g.throttle<.61:_show(g,2,"Держи педаль и добавь тягу до 70%","Отпусти тормоз   /   виток %d° из 360°"%arc,"level")
                else:_step(g,2,"Виток  %d° / 360°    ·    снижение %d м"%[arc,roundi(c._height-p.position.y)],"left" if c._turns<0 else "right")
                progress=arc/360.
            else:_step(g,3,"Держи горизонт полсекунды","pedal_center" if absf(g.hud.rudder)>.1 else "level")
        5:
            var sec:=maxi(0,ceili(90.-c.time))
            var info:="%d с   ·   %d очков   ·   серия ×%d"%[sec,c.total,maxi(1,c.combo)]
            var loop:bool=c._loop.peak>.16
            var barrel:bool=c._roll.peak>.16
            if c.active>0:_show(g,3,c._step_line,info,"")
            elif c._hold>0. or (not loop and not barrel and (absi(tilt)>7 or absi(nose)>8)):
                var correction:="center"
                if absi(tilt)>4:correction="unbank" if tilt>0 else "unbank_right"
                elif absi(nose)>3:correction="pull_soft" if nose<0 else "push"
                _show(g,1,"Выровняй крылья и нос",info,correction)
            elif barrel and not loop:
                _show(g,0 if not c.last else 3,"Держи до конца бочки","%d° из 360°    ·    "%roundi(rad_to_deg(c._roll.peak))+info,"roll_left" if c._roll.progress>0 else "roll")
            elif c.last==7 or loop:_show(g,2,"Петля. Тяни стик %s до оборота",info,"pull")
            else:_show(g,0 if not c.last else 3,"Бочка. Держи стик вправо",info,"roll")
            progress=c.time/90.
        8,9:
            var deg:=roundi(rad_to_deg(c._peak)) if c.active>0 else 0
            var left:bool=c._roll.progress>0.
            var direction:="roll_left" if left else "roll"
            var caption:="Оборот  %d° / 360°    ·    тяга %d%%"%[deg,roundi(g.throttle*100.)]
            if c.active==0 and (g.throttle<.8 or absf(p.roll)>.35 or p.basis.y.y<.85):
                if g.throttle<.8:_step(g,0,"Подними правый ползунок примерно до 90%")
                else:_show(g,0,"Сначала выровняй крылья","Крен  %d°    ·    вернись к горизонту"%tilt,"unbank" if tilt>0 else "unbank_right")
            elif c.active==0:
                _step(g,1,"Держи до полного оборота   /   0° из 360°")
            elif deg<125:
                if k==9 and left:_show(g,1,"Продолжай держать стик влево",caption,direction)
                else:_step(g,1,caption)
            elif deg<342:_step(g,2,caption,"pull" if k==8 else direction)
            else:_step(g,3,caption,"center" if deg>=354 else "pull" if k==8 else direction)
            progress=deg/360.
        10:
            var bank:=absi(tilt)
            var gain:=roundi(p.position.y-c._height) if c.active else 0
            var target:=15 if p.takeoff_speed<45. else 22
            var info:="Поворот  %d° / 180°    ·    набор  %d / %d м"%[arc,gain,target]
            if not c.active or (bank<45 and arc<145):
                var left:bool=tilt< -4 or c._turns<-.1
                _show(g,0,"Крен %s до 55–60°"%("влево" if left else "вправо"),"Текущий крен  %d°    ·    затем верни стик к центру"%tilt,"roll_left" if left else "roll")
            elif arc<169:
                if bank>70:_show(g,1,"Уменьши крен до 60°",info,"unbank" if tilt>0 else "unbank_right")
                elif gain<target:_step(g,1,info)
                else:_step(g,2,info,"pull_soft" if nose<6 else "center")
            else:_step(g,3,info,("unbank" if tilt>0 else "unbank_right") if bank>12 else "center")
            progress=arc/180.

func _rotor(g,c,p):
    var offset:Vector3=c._ref.transposed()*(p.position-c._anchor)
    var arc:=roundi(rad_to_deg(absf(c._turns)))
    var slow:bool=p.velocity.length()<1.45
    var stopping:bool=p.rotor.hold
    match _exercise:
        11:
            var hover:float=clampf(c._flat,0.,3.)
            if not stopping and not slow:_step(g,0,"Погаси скорость   /   %d км/ч"%roundi(p.instrument_speed()*3.6))
            elif g.hud.stick.length()>.08:_step(g,1,"Не трогай педали")
            elif absf(g.throttle-.5)>.06:_step(g,2,"Верни ползунок шага к середине")
            else:_step(g,3,"Висение  %.1f / 3,0 с    ·    не трогай управление"%hover)
            progress=hover/3.
        12:
            if not slow and arc<5 and not stopping:_step(g,0,"Не отклоняй левый стик")
            elif arc<166:
                _step(g,1 if arc<60 else 2,"Поворот  %d° / 180°    ·    не наклоняй корпус"%arc,"left" if c._turns<0 else "right")
            else:_step(g,3,"Поворот  %d°    ·    удерживай позицию"%arc)
            progress=arc/180.
        13:
            var dist:=absf(offset.x)
            var left:=offset.x<-.6
            if absf(g.throttle-.5)>.05:_step(g,0,"Шаг должен быть в середине")
            elif dist<21.:
                _show(g,1 if dist<3. else 2,"Стик на треть "+("влево" if left else "вправо"),"Сдвиг  %d / 25 м    ·    на 22 м включи висение"%roundi(dist),"left_soft" if left else "right_soft")
            elif stopping and slow and dist<25.:_show(g,2,"Добавь ещё немного сдвига","До отметки  %.1f м"%(25.-dist),"left_soft" if left else "right_soft")
            else:_step(g,3,"Сдвиг  %d / 25 м    ·    дождись остановки"%roundi(dist))
            progress=dist/25.
        14:
            var info:="Высота от старта  %+.0f / 35 м"%offset.y
            if offset.y<31. and g.throttle<.7 and not stopping:_step(g,0,info)
            elif offset.y<32.:_step(g,1 if offset.y<10. else 2,info)
            elif stopping and slow and offset.y<35.:_step(g,0,"Осталось набрать  %.1f м"%(35.-offset.y))
            else:_step(g,3,info)
            progress=offset.y/35.

func _landing(a,p):
    var g=a.g
    var speed:=roundi(p.speed*3.6)
    var runway:=0 if _exercise==7 else int(a.prefs.get("field",0))
    var strip:Vector2=p.strips[runway-1] if runway else Vector2.ZERO
    var distance:=roundi(Vector2(p.position.x,p.position.z).distance_to(strip))
    var line:int=roundi(p.position.z-strip.y)
    var landing:bool=_exercise==6
    var adjusted:float=Course.entry_speed(g.vehicle_id(),6)*3.6
    var target:=roundi(adjusted*(1.17 if line>3000 else 1.))
    var info:="ВПП 0%d   ·   %d м до центра   ·   %d км/ч"%[runway+1,distance,speed]
    var step:=1 if landing else 2
    var sink:float=-p.velocity.y
    progress=clampf(1.-distance/(2050. if landing else 5250.),0.,.98)
    if not p.airborne:
        if p.strip_index(p.position)!=runway:
            _show(g,3,"Нужна ВПП 0%d. Нажми «Повтор»"%(runway+1),"Касание засчитывается только на выбранной полосе","")
            bad=true
        else:_show(g,3,"Убери тягу и зажми «Тормоз»","До полной остановки    ·    %d км/ч"%speed,"zero" if g.throttle>.04 else "brake")
    elif not landing and a._smash<0:
        _step(g,0,"Смотри на ВПП 01. Один из приборов скоро погаснет.")
    elif line< -1050:
        _show(g,3,"Полоса заканчивается","Для нового захода нажми «Повтор»","")
        bad=true
    elif g.altitude<35. and (sink>6.8 or absf(p.roll)>.21):
        if absf(p.roll)>.21:_show(g,step,"Выровняй крылья",info,"unbank" if p.roll>0 else "unbank_right")
        else:_show(g,step,"Слишком быстро вниз. Чуть подними нос","Снижение %.1f м/с    ·    перед касанием нужно 1–3 м/с"%sink,"pull_soft")
        bad=true
    elif absf(p.position.x-strip.x)>30. and g.altitude>15.:
        _show(g,0,"Совмести нос с полосой",info,"right" if p.position.x<strip.x else "left")
    elif line<=3050 and not p._fixed_gear and (not g.gear_down or not g.flap_down):
        _show(g,step,"Выпусти шасси" if not g.gear_down else "Выпусти закрылки",info,"gear" if not g.gear_down else "flap")
    elif g.altitude<12.:
        _show(g,2 if landing else 3,"Выровняй нос и убери тягу","Снижение %.1f м/с   ·   после касания зажми тормоз"%maxf(sink,0.),"zero" if g.throttle>.04 else "pull_soft" if sink>3. else "center")
    elif speed<target*.8:
        _show(g,step,"Плавно добавь тягу","Цель %d км/ч    ·    сейчас %d км/ч"%[target,speed],"level")
    elif speed>target*1.18:
        _show(g,step,"Снизь скорость до %d км/ч"%target,info,"zero" if g.throttle>.27 else "brake")
    else:
        var target_sink:=clampf(p.speed*p.position.y/maxf(200.,float(line-770)),1.,10.)
        var gesture:="push" if sink<target_sink-1.6 else "pull_soft" if sink>target_sink+1.6 else "center"
        var guide:="Чуть опусти нос" if gesture=="push" else "Чуть подними нос" if gesture=="pull_soft" else "Держи плавное снижение"
        if not landing and line>3050:guide="Отказ прибора. "+guide
        _show(g,1 if line>3050 else step,guide,info,gesture)

func _line(h,text:String,center:Vector2,px:int,width:float,tone:Color):
    var font=h._face
    var fs:=clampi(roundi(px*float(h._option6("text",100))*.01),14,px+2)
    while fs>12 and font.get_string_size(text,0,-1,fs).x>width-4.:fs-=1
    var top:float=center.y+(font.get_ascent(fs)-font.get_descent(fs))*.5
    h.draw_string(font,Vector2(center.x-width*.5,top).round(),text,HORIZONTAL_ALIGNMENT_CENTER,width,fs,tone)

func draw(a,h):
    var box:=band(h)
    var l:=box.position
    var middle:=box.get_center()
    var tone:=WARN if bad else GREEN if settled else HOT
    var time:Rect2=h._buttons.flare
    h._plate(time,HOT if a.slow else h.EDGE,a.slow)
    if review:
        _line(h,"РАЗБОР" if bad else "ДАЛЬШЕ",time.get_center(),18,time.size.x-10.,tone)
    else:
        _line(h,"×0,45" if a.slow else "×1",time.get_center()-Vector2(0,10),22,time.size.x-10.,tone if a.slow else WHITE)
        _line(h,"ВРЕМЯ",time.get_center()+Vector2(0,14),15,time.size.x-10.,DIM)
    h.draw_rect(box,PAD)
    h.draw_line(l,l+Vector2(box.size.x,0),Color("748498a8"))
    var divider:=l.x+99.
    h.draw_line(Vector2(divider,l.y+8.),Vector2(divider,box.end.y-8.),Color("99afc653"))
    var status:="СТАРТ" if waiting else "ПОВТОР" if bad and settled else "ЗАЧЁТ" if settled else "ПОЛЁТ" if exam else "ШАГ %d / 4"%(index+1)
    _line(h,status,l+Vector2(50.,19.),16,87.,tone)
    if settled and not bad:
        for j in 3:
            h.draw_set_transform(l+Vector2(28.+j*22.,40.),0.,Vector2(.94,.94))
            h.draw_colored_polygon(a._coach._glyphs[j],tone if j<a._coach.stars else Color("506072"))
        h.draw_set_transform(Vector2.ZERO)
    else:
        for j in 4:
            h.draw_rect(Rect2(l.x+17.+j*17.,l.y+38.,14.,3.),tone if (j<=index and not exam) else Color("475769"))
    var width:=box.size.x-142.
    _line(h,message,Vector2(divider+width*.5+7.,l.y+16.),21,width,WHITE)
    _line(h,reason,Vector2(divider+width*.5+7.,l.y+39.),16,width,tone if bad else DIM)
    var p:=Vector2(box.end.x-21.,middle.y)
    if waiting:
        h.draw_colored_polygon(PackedVector2Array([p+Vector2(-6,-9),p+Vector2(8,0),p+Vector2(-6,9)]),tone)
    else:
        for side in [-1,1]:h.draw_rect(Rect2(p.x+side*4.-1.5,p.y-7.,3.,14.),DIM)
    if progress>.001:h.draw_rect(Rect2(l.x,box.end.y-2.,box.size.x*clampf(progress,0.,1.),2.),tone)
    if not exam and not settled:_indicate(a,h)

func _indicate(a,h):
    var g=a.g
    var level:=Cues.throttle(cue)
    if level>=0.:
        var r:Rect2=h._buttons.throttle
        var y:=r.end.y-23.-(r.size.y-93.)*level
        h.draw_line(Vector2(r.position.x+7.,y),Vector2(r.end.x-7.,y),HOT,3.,true)
        h.draw_rect(r.grow(2.),HOT,false,2.,true)
    elif cue in ["right","left","pedal_center"]:
        var right:Rect2=h._buttons.right
        var left:Rect2=h._buttons.left
        var r:=left.merge(right) if h._joined_pedals() else (right if cue=="right" else left)
        if cue=="pedal_center" and not h._joined_pedals():
            h.draw_rect(left.grow(2.),HOT,false,2.,true)
            h.draw_rect(right.grow(2.),HOT,false,2.,true)
        else:
            h.draw_rect(r.grow(2.),HOT,false,2.,true)
            var target:=r.get_center()
            if h._joined_pedals():target.x+=r.size.x*(.396 if cue=="right" else -.396 if cue=="left" else 0.)
            h.draw_circle(target,12.,HOT,false,3.,true)
    elif cue in ["brake","acro","gear","flap"] and h._buttons.has(cue):
        h.draw_rect(h._buttons[cue].grow(2.),HOT,false,2.,true)
    elif cue!="":
        var center:Vector2=h._neutral if h._pad_finger else h._pad
        var travel:float=h._buttons.stick.size.x*.342
        var offset:=Cues.stick(cue,g.invert)*travel
        var src:=center
        var dst:=center+offset
        var edge:Rect2=h._area.grow(-13.)
        dst=dst.clamp(edge.position,edge.end)
        if offset.length()>4.:
            var dir:=offset.normalized()
            src+=dir*minf(24.,offset.length()*.45)
            h.draw_line(src,dst,Color("221a16ce"),6.,true)
            h.draw_line(src,dst,HOT,3.,true)
            for sign_x in [-1.,1.]:h.draw_line(dst,dst-dir.rotated(sign_x*.56)*11.,HOT,3.,true)
        h.draw_circle(dst,14.,HOT,false,2.4,true)
        if _exercise in [2,3] and index in [1,2]:h.draw_rect(h._buttons.brake.grow(2.),HOT,false,1.8,true)
