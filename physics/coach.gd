extends RefCounted
## Judges trajectories sampled from the simulated airframe. No scripted
## transformations: the same inputs must actually complete the manoeuvre.
const Course=preload("res://physics/syllabus.gd")
const TITLES:=Course.TITLES
const HINTS:=Course.HINTS
const Record=preload("res://flight/records.gd")
const GOLD:=Color("eeb265")
const BLUE:=Color("7ee3ec")
const RED:=Color("ff7c68")
const STROKE:=Color("92bace58")
var mode:=0
var active:=0
var time:=0.
var total:=0
var combo:=0
var last:=0
var finished:=false
var result:=""
var detail:=""
var guide:=""
var score:=0
var points:=PackedVector3Array()
var display:=PackedVector3Array()
var goal:=PackedVector3Array()
var failed:=false
var _hold:=0.
var _sample:=0.
var _elapsed:=0.
var _flat:=0.
var _turns:=0.
var _arc:=0.
var _height:=0.
var _path:=0.
var _lowest:=INF
var _ref:=Basis.IDENTITY
var _old:=Basis.IDENTITY
var _spin_prev:=0.
var _stage:=0
var _peak:=0.
var _left:=0.
var _right:=0.
var _last_side:=0
var _cycles:=0
var _gap:=0.
var _spin_count:=0
var _combo_at:=-20.
var _loop=Record.Rotation.new(Vector3.RIGHT,45.)
var _roll=Record.Rotation.new(Vector3.BACK,18.)

var stars:=0
var stamp:=0
var bonus:=""
var _anchor:=Vector3.ZERO
var _load_peak:=1.
var _load:=1.
var _last_v:=Vector3.ZERO
var _min_height:=INF
var _stage_words:Array=[]
var _available:Array=[]
var _step_line:=""
var _last_step:=-1
var _strokes:Array[PackedVector2Array]=[]
var _targets:Array[PackedVector2Array]=[]
var _glyphs:Array[PackedVector2Array]=[]

func begin(exercise:int,airframe,inverted:=false):
    mode=exercise
    _old=airframe.basis
    _last_v=airframe.velocity
    _available=Course.available(airframe.airframe)
    for word in Course.STEPS[mode]:_stage_words.append(word.replace("%s","вверх" if inverted else "вниз"))
    for j in 3:
        _strokes.append(PackedVector2Array())
        _targets.append(PackedVector2Array())
        var star:=PackedVector2Array()
        for k in 10:star.append(Vector2.UP.rotated(k*TAU/10.)*(8. if k%2==0 else 3.8))
        _glyphs.append(star)
    guide=HINTS[mode]
    if mode>0:_tell(0)
    if mode in [1,2,3,4,8,9,10,11,12,13,14]:goal=_ideal(mode)
    if mode>=11:_capture(mode,airframe)

func _tell(step:int):
    if _last_step==step:return
    _last_step=step
    _step_line=_stage_words[step]

func _capture(event:int,p):
    active=event
    _elapsed=0.
    _height=p.position.y
    _anchor=p.position
    _min_height=INF
    _load_peak=1.
    _path=0.
    _lowest=p.speed
    _flat=0.
    _stage=0
    _peak=0.
    _left=0.
    _right=0.
    _cycles=0
    _last_side=0
    _turns=0.
    _arc=0.
    _spin_count=0
    _gap=0.
    _ref=Basis(Vector3.DOWN,p.heading)
    _spin_prev=p.heading
    points.clear()
    _sample=0.
    if mode==5:goal=_ideal(event)

func _settle(title:String,quality:float=0.,note:=""):
    failed=quality<=0.
    var penalty:=minf(24.,maxf(0.,_load_peak-9.)*3.) if mode not in [6,7] else 0.
    if mode not in [6,7] and _min_height<60.:penalty+=12.
    score=0 if failed else clampi(roundi(quality-penalty),1,100)
    stars=Course.grade(score)
    bonus=""
    if mode!=5:stamp+=1
    result=title if failed else "%s · %d/100"%[title,score]
    detail=note if note!="" else ("Ошибка на %.1f с"%_elapsed if failed else "Время %.1f с"%_elapsed)
    if not failed and mode==5:
        var different:=time-_combo_at<12. and active!=last and last>0
        combo=mini(5,combo+1) if different else 1
        var gain:=score+20*(combo-1)
        total+=gain
        _combo_at=time
        last=active
        detail="Связка ×%d · +%d"%[combo,gain]
    _hold=5.5 if mode!=5 else 1.
    display=points.duplicate()
    points.clear()
    active=0
    _loop.reset()
    _roll.reset()
    _last_step=-1

func _abort(why:String):
    _settle(why,0.,"Сбой на %.1f с"%_elapsed)

func _capture_point(p,dt:float):
    _sample-=dt
    if _sample>0.:return
    _sample=.1
    var next:Vector3
    match active:
        2:
            next=Vector3(sin(p.roll),clampf(1.-_elapsed/6.,-1.,1.),cos(p.roll)-1.)
        9:next=_ref.transposed()*p.basis.y
        10,12:next=Vector3(sin(_turns),clampf((p.position.y-_height)*.004,-1.,1.),-cos(_turns))
        11,13,14:next=(_ref.transposed()*(p.position-_anchor)/45.).limit_length(1.)
        4:
            next=Vector3(sin(_turns),clampf(1.-_elapsed/8.,-1.,1.),-cos(_turns))*.85
        _:
            next=_ref.transposed()*(-p.basis.z)
    points.append(next)
    if points.size()>310:points.remove_at(0)

func tick(p,dt:float,clearance:=INF):
    if mode in [0,6,7] or dt<=0. or finished:return
    var gforce:=((Vector3(p.velocity)-_last_v)/(dt*9.81)+Vector3.UP).dot(p.basis.y)
    _load=lerpf(_load,clampf(gforce,-14.,16.),1.-exp(-dt*12.))
    _last_v=p.velocity
    if not p.airborne:
        if active>0:_abort("Касание земли")
        return
    time+=dt
    if mode==5 and time>=90.:
        finished=true
        score=mini(100,roundi(total*.54))
        stars=Course.grade(score)
        failed=stars==0
        if not failed:stamp+=1
        result="Итог · %d очков"%total
        detail="Программа завершена"
        return
    _hold=maxf(0.,_hold-dt)
    var prior:=_old
    _old=p.basis
    if _hold>0.:return
    _min_height=minf(_min_height,clearance)
    _load_peak=maxf(_load_peak,absf(_load))
    if mode>=11:
        _rotary(p,dt)
        return
    var pitch:float=-p.basis.z.y
    var level:bool=p.basis.y.y>.89 and absf(pitch)<.24 and not p.stalled
    var pdelta:float=atan2(-prior.y.dot(p.basis.z),prior.z.dot(p.basis.z))
    var spin_step:=angle_difference(_spin_prev,p.heading)
    if mode in [8,9,10]:
        _fixed(p,prior,dt,level)
        return
    if active==0:
        _tell(0)
        guide=HINTS[mode]
        if mode in [1,5] and pitch>.87 and p.velocity.y>8. and (mode!=5 or p.speed<p.takeoff_speed*1.6):
            _capture(1,p)
        elif mode in [4,5] and (p.stalled or p.speed<p.takeoff_speed*.85) and p.velocity.y< -3. and absf(angle_difference(atan2(-prior.z.x,prior.z.z),p.heading))>dt*.15 and pitch<.22:
            _capture(4,p)
            spin_step=0.
        # Enter a falling leaf only at low energy in the mixed programme.
        # A quick roll also dips a wing and descends on the second half.
        elif (mode==2 or (mode==5 and p.speed<1.53*p.takeoff_speed)) and p.velocity.y< -1. and absf(p.roll)>.23 and p.basis.y.y>.3:
            _capture(2,p)
        elif mode in [3,5] and (mode!=5 or 3 in _available) and p.speed<1.6*p.takeoff_speed and pdelta>dt*.42 and p.basis.y.y>.42:
            _capture(3,p)
        elif mode==5:
            if _loop.sample(prior,p.basis,dt):
                active=6
                _settle("Петля",80.)
            elif _roll.sample(prior,p.basis,dt):
                active=7
                _settle("Бочка",55.)
        if active==0:return
    _elapsed+=dt
    _flat=_flat+dt if level else 0.
    _path+=dt*p.velocity.length()
    _lowest=minf(_lowest,p.speed)
    _capture_point(p,dt)
    match active:
        1:
            if _stage==0:
                _tell(1 if pitch<.97 else 2)
                guide="Минимум %.1f м/с"%_lowest
                if _lowest<12. and p.velocity.y< -1.:_stage=1
                elif pitch<.72 or _elapsed>18.:_abort("Не было остановки")
            elif _stage==1:
                _tell(2)
                guide="Остановка · скольжение"
                if pitch<-.18:_stage=2
                elif _elapsed>26.:_abort("Не было разворота")
            else:
                _tell(3)
                guide="Удержи горизонт"
                if _flat>.45:_settle("Колокол",100.-_lowest*3.1-absf(p.roll)*26.,"Минимум %.1f м/с"%_lowest)
                elif _elapsed>42.:_abort("Выход затянулся")
        2:
            _gap+=dt
            var side:=int(signf(p.roll)) if absf(p.roll)>.23 else 0
            if side!=0 and side!=_last_side:
                if _last_side!=0:_cycles+=1
                _gap=0.
                _last_side=side
            _left=maxf(_left,-p.roll)
            _right=maxf(_right,p.roll)
            _tell(1 if not side and not _cycles else 2 if _cycles<2 else 3)
            guide="Лист · %d/4 смен крена"%_cycles
            if absf(p.roll)>1.35:_abort("Слишком большой крен")
            elif _gap>4.5 or _elapsed>18.:_abort("Потерян ритм")
            elif _cycles>=4:
                var symmetry:=minf(_left,_right)/maxf(_left,_right)
                if _height-p.position.y<4.:_abort("Нет снижения")
                elif symmetry<.48:_abort("Разный размах")
                else:_settle("Падающий лист",symmetry*100.,"Симметрия %d%%"%int(symmetry*100.))
        3:
            _turns+=pdelta
            _arc+=absf(pdelta)
            _peak=maxf(_peak,_turns)
            _tell(1 if _turns<1.6 else 2 if _turns<5.6 else 3)
            guide="Чакра · %d°"%roundi(rad_to_deg(_turns))
            if _turns>=deg_to_rad(349.) and p.basis.y.y>.72:
                var clean:=_turns/maxf(.1,_arc)
                var penalty:=35.*smoothstep(80.,390.,_path)
                _settle("Чакра",100.*clean-penalty,"Оборот %.1f с"%_elapsed)
            elif _peak-_turns>.48:_abort("Обратное вращение")
            elif _elapsed>9.2 or _path>470.:_abort("Слишком широкая дуга")
            elif absf(_ref.x.dot(p.basis.x))<.67:_abort("Потеря плоскости")
        4:
            _spin_prev=p.heading
            if absf(spin_step)<.32 and absf(pitch)<.985:
                _turns+=spin_step
                _arc+=absf(spin_step)
            _spin_count=maxi(_spin_count,floori(absf(_turns)/TAU))
            _tell(3 if _spin_count else 2 if _arc>1. else 1)
            guide="Штопор · витки %d"%_spin_count
            if _spin_count>0:guide+=" · выход"
            if _flat>.5:
                if _spin_count>0 and _height-p.position.y>10.:
                    _settle("Штопор",100.*absf(_turns)/maxf(.1,_arc),"Выход · витков %d"%_spin_count)
                else:_abort("Виток не завершён")
            elif _elapsed>32.:_abort("Нет выхода")

func _fixed(p,prior:Basis,dt:float,level:bool):
    if active==0:
        _tell(0)
        guide=TITLES[mode]
    if mode==10:
        if active==0:
            if absf(p.roll)<.27 or p.basis.y.y<.3:return
            _capture(mode,p)
        _elapsed+=dt
        _capture_point(p,dt)
        var dh:=angle_difference(_spin_prev,p.heading)
        _spin_prev=p.heading
        if absf(dh)>.3 or p.basis.y.y<-.3:
            _abort("Слишком резкий крен")
            return
        _turns+=dh
        _arc+=absf(dh)
        var sweep:=absf(_turns)
        var rise:float=p.position.y-_height
        guide="%d°  ·  %+.0f м"%[roundi(rad_to_deg(sweep)),rise]
        _tell(1 if rise<14. else 2 if sweep<2.66 else 3)
        _flat=_flat+dt if level and sweep>2.66 else 0.
        if _flat>.35 and sweep<3.65:
            if rise<(15. if p.takeoff_speed<45. else 22.):_abort("Нет набора высоты")
            else:_settle("Разворот",100.-absf(PI-sweep)*50.-(_arc-sweep)*12.)
        elif sweep>3.7 or _elapsed>65.:_abort("Проверь курс")
        return
    var turn=_loop if mode==8 else _roll
    var success:bool=turn.sample(prior,p.basis,dt)
    if active==0:
        if turn.peak<.08 and not success:return
        _capture(mode,p)
    _elapsed+=dt
    _capture_point(p,dt)
    _peak=maxf(_peak,turn.peak)
    var fraction:=_peak/TAU
    _tell(1 if fraction<.32 else 2 if fraction<.88 else 3)
    guide="%s  ·  %d°"%[TITLES[mode],roundi(rad_to_deg(_peak))]
    if success:
        var lost:=absf(_height-p.position.y)
        var cost:=minf(32.,lost/(18. if mode==8 else 4.))
        _settle(TITLES[mode],100.-cost-maxf(0.,1.-p.basis.y.y)*40.)
    elif turn.elapsed<=0.:_abort("Вернись к горизонту")

func _rotary(p,dt:float):
    if active==0:_capture(mode,p)
    _elapsed+=dt
    _capture_point(p,dt)
    var delta:Vector3=_ref.transposed()*(p.position-_anchor)
    var horizontal:=Vector2(delta.x,delta.z).length()
    var slow:bool=p.velocity.length()<1.45 and p.basis.y.y>.985
    var dh:=angle_difference(_spin_prev,p.heading)
    _spin_prev=p.heading
    if absf(dh)>.29:
        _abort("Повтори без рывков")
        return
    _turns+=dh
    _arc+=absf(dh)
    var target:=false
    var penalty:=0.
    var duration:=1.4
    match mode:
        11:
            duration=3.
            if _stage==0:
                if slow:
                    _anchor=p.position
                    _stage=1
                _tell(0)
            else:
                target=slow and delta.length()<3.
                _tell(1 if not slow else 2 if _flat<1. else 3)
                if delta.length()>3.:_stage=0
                penalty=delta.length()*9.
            guide="Висение · %.1f / 3 с"%_flat
        12:
            var sweep:=absf(_turns)
            _tell(0 if not slow and sweep<.1 else 1 if sweep<1. else 2 if sweep<2.74 else 3)
            guide="Курс  ·  %d° / 180°"%roundi(rad_to_deg(sweep))
            if horizontal>22. or absf(delta.y)>12. or sweep>3.6:
                _abort("Удержи точку")
                return
            target=absf(sweep-PI)<.36 and absf(dh)<dt*.11 and slow
            penalty=absf(sweep-PI)*65.+horizontal
        13:
            var shift:=absf(delta.x)
            _tell(0 if shift<.2 and absf(p.velocity.y)>1. else 1 if shift<4. else 2 if shift<21. else 3)
            guide="Сдвиг  ·  %d / 25 м"%roundi(shift)
            if absf(delta.z)>22. or absf(delta.y)>17. or shift>85.:
                _abort("Удержи направление")
                return
            target=shift>=25. and slow
            penalty=absf(delta.z)+absf(delta.y)+maxf(0.,shift-32.)*.48
        14:
            _tell(0 if delta.y<1. else 1 if delta.y<10. else 2 if delta.y<30. else 3)
            guide="Подъём  ·  %d / 35 м"%roundi(delta.y)
            if horizontal>25. or delta.y>98.:
                _abort("Удержи вертикаль")
                return
            target=delta.y>=35. and slow
            penalty=horizontal+maxf(0.,delta.y-43.)*.6
    _flat=_flat+dt if target else 0.
    if _flat>=duration:_settle(TITLES[mode],100.-penalty)
    elif _elapsed>46.:_abort("Время вышло")

func finish_landing(value:float):
    if mode not in [6,7] or finished:return
    finished=true
    _settle(TITLES[mode],maxf(value,1.))

func _ideal(figure:int)->PackedVector3Array:
    var data:=PackedVector3Array()
    for i in 49:
        var a:=i/48.
        match figure:
            1:
                var f:=PI*.5-PI*a if a<.82 else lerpf(-PI*.32,0.,(a-.82)/.18)
                data.append(Vector3(0.,sin(f),-cos(f)))
            2:
                var v:=cos(a*TAU*2.)*.62
                data.append(Vector3(v,1.-a*2.,sqrt(1.-v*v)-1.))
            3,8:data.append(Vector3(0.,sin(a*TAU),-cos(a*TAU)))
            9:data.append(Vector3(sin(a*TAU),cos(a*TAU),0.))
            10,12:data.append(Vector3(sin(a*PI),a*.42 if figure==10 else 0.,-cos(a*PI)))
            11:data.append(Vector3(.08*sin(a*TAU),.08*cos(a*TAU),0.))
            13:data.append(Vector3(1.3*a-.65,0.,0.))
            14:data.append(Vector3(0.,a*.84,0.))
            4:data.append(Vector3(sin(a*TAU),1.-2.*a,-cos(a*TAU))*.85)
    return data

func _projection(points3:PackedVector3Array,index:int,c:Vector2,pool:Array[PackedVector2Array]):
    pool[index].resize(points3.size())
    for i in points3.size():
        var v:=points3[i]
        var dot2:=Vector2(v.x,-v.y) if index==0 else Vector2(-v.z,-v.y) if index==1 else Vector2(v.x,v.z)
        pool[index][i]=c+dot2*24.

func plot(h,origin:Vector2):
    var settled:=_hold>0. or finished
    var line:=result if settled else "%d/4  ·  "%(_last_step+1)+_step_line
    var sub:=detail if settled else guide
    if mode==5 and not finished:sub="%d с   ·   %d очков"%[ceili(90.-time),total]
    h._plate(Rect2(origin,Vector2(224,124)))
    var mid:=origin.x+112.
    var size:=15
    while size>11 and h._width(line,size)>208:size-=1
    h._text(line,Vector2(mid,origin.y+16),size,RED if _hold>0. and failed else GOLD)
    var shown:=points if active>0 else display
    for i in 3:
        var at:=origin+Vector2(40.+72.*i,53.)
        h.draw_line(at-Vector2(27,0),at+Vector2(27,0),STROKE)
        h.draw_line(at-Vector2(0,27),at+Vector2(0,27),STROKE)
        if goal.size()>1:
            _projection(goal,i,at,_targets)
            h.draw_polyline(_targets[i],Color(GOLD,.47),2.,true)
        if shown.size()>1:
            _projection(shown,i,at,_strokes)
            var pts:=_strokes[i]
            h.draw_polyline(pts,BLUE,1.8,true)
            h.draw_circle(pts[-1],3.,RED if active==0 and failed else BLUE)
        h._text(["ФРОНТ","СБОКУ","СВЕРХУ"][i],at+Vector2(0,38),11,Color("98b5ce"))
    if settled and stars>0 and (mode!=5 or finished):
        for i in 3:
            h.draw_set_transform(origin+Vector2(22.+18.*i,110.))
            h.draw_colored_polygon(_glyphs[i],GOLD if i<stars else STROKE)
        h.draw_set_transform(Vector2.ZERO)
        h._text(bonus if not bonus.is_empty() else "Личный зачёт",Vector2(mid+28.,origin.y+110),13,BLUE)
    else:
        var fontsize:=14
        while fontsize>10 and h._width(sub,fontsize)>208.:fontsize-=1
        h._text(sub,Vector2(mid,origin.y+110),fontsize,BLUE)
