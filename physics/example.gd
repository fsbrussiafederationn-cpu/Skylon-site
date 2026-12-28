extends RefCounted
## A small, read-only replay of one graded attempt. Only the hangar camera and
## control surfaces move. This never advances a live flight or grants rewards.
## The source of the 12 Hz samples is verification/school_flights.gd.
const Course=preload("res://physics/syllabus.gd")
const Cues=preload("res://physics/instruction.gd")
const Fleet=preload("res://fleet/catalog.gd")
const STRIDE:=19
const HZ:=12.
const PAPER:=Color("f1f5fb")
const DIM:=Color("b3c2d4")
const AMBER:=Color("ffd398")
const FAINT:=Color("b6d2e536")
const MID:=HORIZONTAL_ALIGNMENT_CENTER
const END:=HORIZONTAL_ALIGNMENT_RIGHT
const SPEEDS:=[.25,.5,1.,2.]
const RATES:=["×0,25","×0,5","×1","×2"]
var active:=false
var playing:=false
var craft:=0
var ex:=0
var rate:=2
var seconds:=0.
var duration:=0.
var frame:=0
var step:=0
var _frac:=0.
var _flight:=PackedFloat32Array()
var _last:=0
var _hull:=Basis.IDENTITY
var _entry:=Transform3D.IDENTITY
var _focus:=Vector3.ZERO
var _stick:=Vector2.ZERO
var _rudder:=0.
var _power:=0.
var _ticks:=0.
var _pending:=false
var chapters=preload("res://physics/chapters.gd").new()
var _by_step:=false
var _ready_time:=0.
var _view:=0
var _track:=Rect2()
var _trail:=PackedVector2Array()
var _route:=PackedVector2Array()
var _start_pos:=Vector3.ZERO
var _horizontal:=Vector3.ZERO
var _plan_view:=false

static func path(id:int,which:int)->String:
    return "res://physics/examples/%02d-%02d.bin"%[id,which]

func load_flight(id:int,which:int)->bool:
    if which not in Course.available(id):return false
    var source:=FileAccess.open_compressed(path(id,which),FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
    if not source or source.get_length()<STRIDE*8 or source.get_length()%int(STRIDE*4)!=0 or source.get_length()>524288:return false
    _flight=source.get_buffer(source.get_length()).to_float32_array()
    source.close()
    craft=id
    ex=which
    _last=floori(_flight.size()/float(STRIDE))-1
    duration=float(_last)/HZ
    chapters.index_flight(_flight,STRIDE,ex)
    _prepare_route()
    return true

func open(s,which:int)->bool:
    if not is_instance_valid(s.stage) or not load_flight(s.game.vehicle_id(),which):return false
    _entry=s.orbit.transform
    _focus=Vector3.UP*float(Fleet.HEIGHT[craft])*.47
    seconds=0.
    _ticks=0.
    _ready_time=.95
    _view=0
    active=true
    playing=true
    rate=1 if duration<8. else 2
    _sample(s,0.)
    return true

func close(s):
    if not active:return
    playing=false
    active=false
    _flight.clear()
    _trail.clear()
    _route.clear()
    s.orbit.transform=_entry
    s.display_plane.set_flying(false)
    s.display_plane.animate(0.,0.)
    s.stage.render_target_update_mode=SubViewport.UPDATE_ONCE
    s._paint_requested=true

func _value(j:int)->float:
    var k:=STRIDE*frame+j
    return lerpf(_flight[k],_flight[k+STRIDE],_frac)

func _rotation(i:int)->Quaternion:
    var k:=STRIDE*i
    return Quaternion(_flight[k+3],_flight[k+4],_flight[k+5],_flight[k+6]).normalized()

func _position(i:int)->Vector3:
    var k:=STRIDE*i
    return Vector3(_flight[k],_flight[k+1],_flight[k+2])

func seek(s,fraction:float):
    if not active:return
    _ready_time=0.
    _ticks=0.
    seconds=clampf(fraction,0.,1.)*duration
    _sample(s,0.)

func scrub(s,x:float):
    playing=false
    seek(s,(x-_track.position.x)/maxf(1.,_track.size.x))

func tap(s,key:String):
    if key.begins_with("movie_part_"):
        var part:=clampi(key.trim_prefix("movie_part_").to_int(),0,3)
        playing=false
        seek(s,chapters.starts[part]/float(_last))
    match key:
        "movie_mode":_by_step=not _by_step
        "movie_run":
            if seconds>=duration:
                seek(s,0.)
                _ready_time=.95
            playing=not playing
        "movie_rate":rate=posmod(rate+1,SPEEDS.size())
        "movie_camera":
            _view=posmod(_view+1,3)
            _sample(s,0.)
        "step_ahead","step_back":
            playing=false
            seek(s,(seconds+(.5 if key=="step_ahead" else -.5))/duration)
    s._paint_requested=true

func tick(s,dt:float):
    if _pending:
        _pending=false
        s.queue_redraw()
    if not active or not playing:return
    if _ready_time>0.:
        _ready_time-=dt
        return
    _ticks+=dt
    if _ticks<1./30.:return
    var advance:=minf(.12,_ticks)*float(SPEEDS[rate])
    _ticks=0.
    seconds=minf(duration,seconds+advance)
    if _by_step and step<3 and seconds*HZ>=chapters.starts[step+1]:
        seconds=chapters.starts[step+1]/HZ
        playing=false
    if seconds>=duration:playing=false
    _sample(s,advance)

func _sample(s,dt:float):
    var at:=seconds*HZ
    frame=clampi(floori(at),0,_last-1)
    _frac=clampf(at-frame,0.,1.)
    step=chapters.locate(at)
    _stick=Vector2(_value(7),_value(8))
    _rudder=_value(9)
    _power=_value(10)
    _hull=Basis(_rotation(frame).slerp(_rotation(frame+1),_frac))
    var p=s.display_plane
    p.controls(_stick,_rudder,_value(12),_value(11))
    p.ground_pose(_value(15),_value(14)>.5,asin(clampf(-_hull.z.y,-1.,1.)))
    p.animate(dt,_power)
    var direction:=Vector3(.34,.17,1.)
    if ex in [1,3,8]:direction=Vector3(1.,.04,.21)
    elif ex in [4,10,12,13,14]:direction=Vector3(.49,.83,1.)
    elif ex in [2,9]:direction=Vector3(.06,.12,1.)
    elif ex in [6,7]:direction=Vector3(.42,.12,1.)
    if _view==1:direction=Vector3(.03,.13,1.)
    if _view==2:direction=Vector3(.92,.56,.47)
    var length:float=maxf(Fleet.SPAN[craft],Fleet.LENGTH[craft])
    var scale:=3.57 if ex in [1,3,4,8] or _view==2 else 3.28 if ex in [2,9,10,12,13] else 2.43
    var inverse:=_hull.transposed()
    s.orbit.position=_focus+inverse*direction.normalized()*length*scale
    s.orbit.look_at(_focus,inverse*Vector3.UP)
    s.stage.render_target_update_mode=SubViewport.UPDATE_ONCE
    _pending=true
    s._paint_requested=true

func _path(s,box:Rect2):
    if frame<2:return
    var origin:=_position(frame).lerp(_position(frame+1),_frac)
    var inverse:=_hull.transposed()
    var scale:=clampf(12./maxf(10.,_value(15)),.064,1.)
    _trail.clear()
    for j in range(frame,maxi(frame-46,0),-1):
        var pos:=_focus+inverse*(_position(j)-origin)*scale
        if s.orbit.is_position_behind(pos):break
        var px:Vector2=box.position+s.orbit.unproject_position(pos)/Vector2(s.stage.size)*box.size
        if not box.grow(-5.).has_point(px):break
        _trail.append(px)
    if _trail.size()>1:s.draw_polyline(_trail,Color("d3e2ef8e"),1.7,true)

func _project(p:Vector3)->Vector2:
    if _plan_view:return Vector2(p.x,p.z)
    return Vector2(p.dot(_horizontal),-p.y)

func _prepare_route():
    _route.clear()
    if ex not in [1,3,4,8,10,13,14]:return
    _start_pos=_position(0)
    _plan_view=ex in [4,10,13]
    var forward:Vector3=-Basis(_rotation(0)).z
    _horizontal=Vector3(forward.x,0.,forward.z).normalized()
    var bounds:=Rect2(Vector2.ZERO,Vector2.ZERO)
    for i in _last+1:
        var v:=_project(_position(i)-_start_pos)
        bounds=bounds.expand(v)
        _route.append(v)
    # Cache the full track once, not a new polyline for every frame.
    var scale:=100./maxf(1.,maxf(bounds.size.x,bounds.size.y))
    for i in _route.size():_route[i]=(_route[i]-bounds.get_center())*scale

func _instrument(s,c:Vector2):
    if _route.is_empty() and ex not in [2,9,12]:return
    var ink:=Color("d4e5f8a2")
    var label:="СВЕРХУ" if _plan_view else "СБОКУ"
    var heading:=Vector2(-_hull.z.x,-_hull.z.z)
    var marker:=c
    var dir:=Vector2.UP
    if not _route.is_empty():
        s.draw_set_transform(c)
        s.draw_polyline(_route,ink,1.9,true)
        s.draw_set_transform(Vector2.ZERO)
        marker+=_route[frame].lerp(_route[frame+1],_frac)
        # Horizontal and vertical projections convey travel, even in a tail slide.
        var j0:=maxi(0,frame-1)
        var j1:=mini(_last,frame+2)
        dir=(_route[j1]-_route[j0]).normalized()
        if dir.is_zero_approx():dir=_project(-_hull.z).normalized()
        if dir.is_zero_approx():dir=Vector2.UP
    else:
        var yaw:bool=ex==12
        label="КУРС" if yaw else "КРЕН"
        s.draw_arc(c,46.,0.,TAU,48,FAINT,2.,true)
        for i in 12:
            var ray:=Vector2.from_angle(PI*i/6.)
            s.draw_line(c+ray*(37. if i%3==0 else 41.),c+ray*46.,ink,1.6,true)
        if yaw:dir=heading.normalized()
        else:
            dir=Vector2(-_hull.x.y,-_hull.y.y).normalized()
            var wing:=dir.orthogonal()
            s.draw_line(marker-wing*31.,marker+wing*31.,AMBER,2.4,true)
        marker+=dir*19.
        s.draw_line(c-dir*16.,marker,AMBER,2.4,true)
    var tip:=marker+dir*6.
    var back:=marker-dir*5.
    for signum in [-1,1]:
        var v:=back+dir.orthogonal()*float(signum)*6.
        s.draw_line(tip,v,Color("162432"),5.,true)
        s.draw_line(tip,v,AMBER,2.5,true)
    s.txt(c.x-71.,c.y+80.,label,15,DIM,680,true,142.,MID)

func _hand(s,r:Rect2):
    var c:=r.position+Vector2(r.size.x*.288,98.)
    var radius:=64.
    s.draw_circle(c,radius,Color("09111c"))
    s.draw_circle(c,radius,Color("8399b3"),false,1.3,true)
    for i in 4:
        var axis:=Vector2.from_angle(PI*i*.5)
        s.draw_line(c+axis*11.,c+axis*62.,FAINT,1.,true)
    var stick:=_stick
    if s.game.invert:stick.y=-stick.y
    var end:=c+stick.limit_length(1.)*51.
    if stick.length_squared()>.01:s.draw_line(c,end,AMBER,3.,true)
    s.draw_circle(end,14.,AMBER,true,-1.,true)
    s.draw_circle(end,8.,Color("503c2f"),true,-1.,true)
    s.txt(c.x-81.,c.y+90.,"СТИК",16,DIM,680,true,162.,MID)
    var throttle:=r.position+Vector2(r.size.x*.734,98.)
    s.draw_line(throttle-Vector2(0,63.),throttle+Vector2(0,63.),FAINT,5.)
    for j in 11:
        var v:=throttle+Vector2(0.,63.-12.6*j)
        var w:=25. if j%5==0 else 17.
        for side in [-1,1]:s.draw_line(v+Vector2(side*10.,0.),v+Vector2(side*w,0.),DIM,1.)
    var ty:=throttle.y+63.-126.*_power
    s.draw_rect(Rect2(throttle.x-25.,ty-6.,50.,12.),AMBER)
    var throttle_name:="ШАГ" if Fleet.rotor(craft) else "ТЯГА"
    s.txt(throttle.x-85.,throttle.y+90.,throttle_name+"  %d%%"%roundi(_power*100.),16,DIM,680,true,170.,MID)
    c.y+=127.
    s.draw_line(c-Vector2(65.,0.),c+Vector2(65.,0.),FAINT,4.,true)
    s.draw_circle(c+Vector2(_rudder*60.,0.),9.,AMBER,true,-1.,true)
    s.txt(c.x-80.,c.y+34.,"ПЕДАЛИ",15,DIM,680,true,160.,MID)
    var state:="ВИСЕНИЕ" if Fleet.rotor(craft) else "ТОРМОЗ"
    var on:bool=_value(18 if Fleet.rotor(craft) else 13)>.5
    var rect:=Rect2(throttle.x-68.,c.y-16.,136.,50.)
    s.draw_rect(rect,Color("46372a") if on else Color("14202d"))
    s.draw_rect(rect,AMBER if on else FAINT,false,1.)
    s.txt(rect.position.x,c.y+15.,state,16,AMBER if on else DIM,680,true,rect.size.x,MID)

func _caption(g)->String:
    if seconds>=duration:return "Показ завершён. Теперь попробуй сам."
    var phrase:String=Cues.LABEL[ex][step]
    if ex==5:
        if _stick.x>.8:phrase="Держи стик вправо до конца бочки"
        elif _stick.y>.8:phrase="Петля. Тяни стик %s до полного оборота"
        else:phrase="Верни крылья и нос к горизонту"
    if ex==2 and step==2:phrase="Поводи стиком влево и вправо, удерживая тормоз"
    if ex==1 and _stick.y<-.15:phrase="Опусти нос и добавь тягу до 70%"
    if ex in [6,7]:
        if _value(14)<.5:phrase="До остановки держи тормоз и тягу на нуле"
        elif _value(1)<12.:phrase="Выровняй нос и убери тягу"
        elif _value(11)<.98 and _value(2)<3050.:phrase="Выпусти шасси и закрылки"
        elif (ex==6 and step==1) or (ex==7 and step==2):
            phrase="Проверь шасси и снижайся по оси полосы"
        elif _value(2)>3040. and step==0:phrase="Запомни курс. Смотри на полосу"
        else:phrase="Держи плавное снижение по центру полосы"
    return Cues.phrase(phrase,g.invert)

static func heading_degrees(pose:Basis)->int:
    # As in flight/player.gd, north points along -Z and east along +X.
    return posmod(roundi(rad_to_deg(atan2(-pose.z.x,pose.z.z))),360)

func draw(s,academy):
    var mid:float=(s.left+s.right)*.5
    var width:=minf(1460.,float(s.right-s.left)-56.)
    var x:=mid-width*.5
    var r:=x+width
    var y:float=s.cy-360.
    var side:=clampf(width*.31,328.,411.)
    var span:=width-side-18.
    var pos:=Vector2(r-side,y+98.)
    s.fade(Rect2(Vector2.ZERO,s.size),Color("182634"),Color("060d15"))
    s._keycap(Rect2(x,y+18.,123.,54.),"back","‹   УРОК",false,17)
    academy._fit(s,x+147.,y+57.,"ПОКАЗ    /    "+Course.TITLES[ex].to_upper(),width-613.,31,PAPER,true)
    s._keycap(Rect2(r-436.,y+18.,212.,54.),"movie_mode","ПАУЗА ПО ШАГАМ" if _by_step else "БЕЗ ОСТАНОВОК",false,16)
    academy._fit(s,r-207.,y+54.,Fleet.NAMES[craft],207.,23,AMBER,true,END)
    s.draw_line(Vector2(x,y+85.),Vector2(r,y+85.),FAINT)
    var area:=Rect2(x,y+98.,span,411.)
    s.fade(area,Color("2a4259"),Color("0e1c2a"))
    var dim:=Vector2(minf(span,411./.426),minf(span*.426,411.))
    var frame_box:=Rect2(area.get_center()-dim*.5,dim)
    for i in range(-4,5):
        var h:=area.get_center().y+32.*i
        s.draw_line(Vector2(x+16.,h),Vector2(x+span-16.,h),Color("bdd9ec32") if i==0 else Color("bdd9ec11"))
    _path(s,frame_box)
    s.draw_texture_rect(s.stage.get_texture(),frame_box,false)
    if span>=668.:_instrument(s,Vector2(x+95.,y+323.))
    var metrics:="%d км/ч     %d м"%[roundi(_value(15)*3.6),roundi(_value(1))]
    s.txt(x+21.,y+132.,metrics,17,PAPER,650)
    var record:="Курс  %03d°"%heading_degrees(_hull)
    if ex in [1,7,8,14]:record="Нос  %+.0f°"%rad_to_deg(asin(clampf(-_hull.z.y,-1.,1.)))
    elif ex in [2,9,10]:record="Крен  %+.0f°"%rad_to_deg(atan2(-_hull.x.y,_hull.y.y))
    s.txt(x+span-221.,y+132.,record,17,DIM,620,false,201.,END)
    var text:=_caption(s.game)
    s.draw_rect(Rect2(x,y+447.,span,62.),Color("0b1621f7"))
    academy._fit(s,x+18.,y+486.,text,span-36.,21,PAPER,false,MID)
    s.draw_rect(Rect2(pos,Vector2(side,411.)),Color("0d1722"))
    s.txt(pos.x+17.,pos.y+34.,"УПРАВЛЕНИЕ",17,DIM,660,true)
    s.txt(pos.x+side-174.,pos.y+34.,"ШАГ  %d / 4"%(step+1),16,AMBER,660,true,152.,END)
    s.draw_line(pos+Vector2(16.,50.),pos+Vector2(side-16.,50.),FAINT)
    _hand(s,Rect2(pos+Vector2(7.,53.),Vector2(side-14.,270.)))
    var camera:String="ВИД   /   "+["АВТО","ПО ОСИ","СБОКУ"][_view]
    s._keycap(Rect2(pos.x+13.,pos.y+343.,side-26.,54.),"movie_camera",camera,false,17)
    var bar:=y+539.
    _track=Rect2(x+27.,bar-26.,width-54.,52.)
    s.zone("movie_seek",_track)
    var from:=Vector2(_track.position.x,bar)
    var end:=Vector2(_track.end.x,bar)
    var handle:=from.lerp(end,seconds/duration)
    s.draw_line(from,end,FAINT,4.)
    s.draw_line(from,handle,AMBER,4.)
    s.draw_circle(handle,8.,AMBER,true,-1.,true)
    s.txt(x+19.,bar-15.,"%.1f с"%seconds,15,PAPER,610)
    s.txt(r-179.,bar-15.,"%.1f с"%duration,15,DIM,610,false,160.,END)
    var segment:=(width-24.)/4.
    for i in 4:
        var cell:=Rect2(x+i*(segment+8.),bar+33.,segment,49.)
        s.zone("movie_part_%d"%i,cell)
        var chosen:=i==step
        s.draw_rect(cell,Color("2d333b") if chosen else Color("16222f"))
        if chosen:s.draw_line(Vector2(cell.position.x,cell.end.y),cell.end,AMBER,2.)
        var label:="%02d    %s"%[i+1,chapters.names[i]]
        academy._fit(s,cell.position.x+8.,cell.position.y+31.,label,segment-16.,18,AMBER if chosen else DIM,false,MID)
    var buttons:=y+635.
    var toggle:="ПОВТОР ПОКАЗА" if seconds>=duration else "ПАУЗА" if playing else "ПРОДОЛЖИТЬ"
    s._keycap(Rect2(x,buttons,span*.44,62.),"movie_run",toggle,false,18)
    s._keycap(Rect2(x+span*.44+14.,buttons,span*.56-14.,62.),"movie_rate","СКОРОСТЬ     "+RATES[rate],false,18)
    s._keycap(Rect2(r-side,buttons,side,62.),"practice","ПОПРОБОВАТЬ САМОМУ",true,19)
