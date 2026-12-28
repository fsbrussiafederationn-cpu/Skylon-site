extends RefCounted
## The same four checkpoints are used in the briefing and during a lesson.
## This view never keeps a reference to a scene, player or HUD.
const Course=preload("res://physics/syllabus.gd")
const Cues=preload("res://physics/instruction.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Deck=preload("res://lobby/deck.gd")
const METAL:=Color("172331ef")
const INK:=Color("0c151fef")
const PAPER:=Color("f1f5fb")
const DIM:=Color("b3c2d4")
const AMBER:=Color("ffd398")
const FAINT:=Color("b6d2e536")
const MID:=HORIZONTAL_ALIGNMENT_CENTER
const END:=HORIZONTAL_ALIGNMENT_RIGHT
var example=preload("res://physics/example.gd").new()
var example_available:=false
var order:Array=[]
var ex:=0
var step:=0
var origin:=""
var started:=0.
var _fixed:=false
var _freeze:=false

func open(s,live:=false):
    var a=s.game.up.aero
    origin=s.panel
    var id:int=s.game.vehicle_id()
    order=Course.ordered(id)
    var preferred:int=a._exercise if a.training else int(a.prefs.get("exercise",0))
    ex=preferred if preferred in order else int(order[0])
    step=a.instructor.index if a.training else 0
    example_available=is_instance_valid(s.stage) and FileAccess.file_exists(example.path(id,ex))
    started=s.t
    _fixed=not Fleet.retractable(id) and not Fleet.rotor(id)
    _freeze=live
    s.panel="academy"
    s.hover=""
    s._paint_requested=true

func close(s):
    if example.active:
        example.close(s)
        return
    if _freeze and s.game.paused:
        s.game.up.aero.instructor.review=false
        s.game.resume()
        return
    s.panel=origin
    s._paint_requested=true
    s.queue_redraw()

func tap(s,key:String):
    var g=s.game
    var a=g.up.aero
    if key in ["back","done"]:
        close(s)
        return
    if key=="watch_step" and example_available:
        example.open(s,ex)
        return
    if example.active:
        if key!="practice":
            example.tap(s,key)
            return
        example.close(s)
    if key.begins_with("drill_"):
        var id:=int(key.trim_prefix("drill_"))
        if id in order:
            ex=id
            example_available=is_instance_valid(s.stage) and FileAccess.file_exists(example.path(g.vehicle_id(),ex))
            step=0
    elif key.begins_with("read_"):step=clampi(int(key.trim_prefix("read_")),0,3)
    elif key in ["step_back","step_ahead"]:step=posmod(step+(1 if key=="step_ahead" else -1),4)
    elif key in ["guide_next","guide_prev"]:
        ex=order[posmod(order.find(ex)+(1 if key=="guide_next" else -1),order.size())]
        example_available=is_instance_valid(s.stage) and FileAccess.file_exists(example.path(g.vehicle_id(),ex))
        s.lesson=posmod(s.lesson+(1 if key=="guide_next" else -1),maxi(s._lessons().size(),1))
        step=0
    elif key=="time":
        a.choose("slow",1)
        g.save_state()
    elif key=="resume" and g.paused:
        a.instructor.review=false
        g.resume()
        return
    elif key in ["practice","exam"] and (g.phase=="menu" or a.training):
        a.prefs.exercise=ex
        g.save_state()
        if g.paused and a.training and ex==a._exercise and a._last_request!="jump":
            a._last_request="coach" if key=="practice" else "exam"
            g.resume()
            a._reset()
            return
        a.choose("coach" if key=="practice" else "exam",1)
        return
    elif key=="plane_select" and g.phase=="menu":
        s.panel="hangar"
        s._select(g.vehicle_id())
    started=s.t
    s._paint_requested=true
    s.queue_redraw()

static func _fit(s,x:float,y:float,value:String,span:float,pt:int,ink:Color,heavy:=false,align:=HORIZONTAL_ALIGNMENT_LEFT):
    var weight:=730 if heavy else 565
    var face=s._font(weight,heavy)
    while pt>13 and face.get_string_size(value,0,-1,pt).x>span-2.:pt-=1
    s.txt(x,y,value,pt,ink,weight,heavy,span,align)

static func _star(s,c:Vector2,filled:bool):
    var star:=PackedVector2Array()
    for i in 10:star.append(c+Vector2.UP.rotated(i*PI*.2)*(8. if i%2==0 else 3.9))
    s.draw_colored_polygon(star,AMBER if filled else Color("4a5b70"))

func _list(s,r:Rect2):
    var aero=s.game.up.aero
    s.draw_rect(r,INK)
    var x:=r.position.x
    var y:=r.position.y
    s.txt(x+17.,y+31.,"УПРАЖНЕНИЯ",17,DIM,675,true)
    s.txt(x+15.,y+31.,"%02d"%order.size(),16,DIM,610,false,r.size.x-32.,END)
    var h:=minf(67.,(r.size.y-50.)/order.size())
    for i in order.size():
        var id:int=order[i]
        var active:=id==ex
        var item:=Rect2(x,y+47.+h*i,r.size.x,h)
        var k:="drill_"+str(id)
        s.zone(k,item)
        if active or s.down==k or s.hover==k:
            s.fade(item,Color("d4a25a35") if active else METAL,Color("35435a55"),false)
        if active:s.draw_rect(Rect2(item.position,Vector2(3.,h)),AMBER)
        var mid:=item.get_center()
        var stars:int=aero._best(id)
        s.draw_line(item.position+Vector2(14.,0.),Vector2(r.end.x-14.,item.position.y),FAINT)
        s.txt(x+16.,mid.y+5.,"%02d"%(i+1),14,AMBER if active else DIM,540)
        _fit(s,x+49.,mid.y+7.,Course.TITLES[id],r.size.x-132.,19,AMBER if active else PAPER)
        for j in 3:_star(s,Vector2(r.end.x-59.+j*19.,mid.y),j<stars)
    if order.size()<=6:
        var h0:=r.end.y-125.
        if h0>y+h*order.size()+50.:
            var fly:=Fleet.rotor(s.game.vehicle_id())
            var lines:=["Левый стик наклоняет корпус.","Правая шкала меняет высоту.","Ползунок снизу разворачивает."] if fly else ["Левый стик управляет носом","и креном. Справа меняй тягу.","Педали помогут держать курс."]
            s.draw_line(Vector2(x+15.,h0-25.),Vector2(r.end.x-15.,h0-25.),FAINT)
            s.txt(x+17.,h0+4.,"УПРАВЛЕНИЕ",16,AMBER,675,true)
            for i in lines.size():_fit(s,x+17.,h0+37.+26.*i,lines[i],r.size.x-34.,16,DIM)

static func _arrow(s,src:Vector2,dst:Vector2):
    var d:=(dst-src).normalized()
    if src.distance_squared_to(dst)<40.:return
    s.draw_line(src,dst,AMBER,2.6,true)
    for k in [-1,1]:s.draw_line(dst,dst-d.rotated(k*.54)*9.,AMBER,2.6,true)

func _demo(s,r:Rect2,cue:String):
    var center:=r.get_center()-Vector2(0,7.)
    var t:=fmod(maxf(0.,s.t-started),2.15)
    var v:=smoothstep(.15,1.05,t)*(1.-smoothstep(1.7,2.1,t))
    if s.game.up.has("mobile") and s.game.up.mobile.prefs.get("reduced",false):v=1.
    var level:=Cues.throttle(cue)
    var rotor:=Fleet.rotor(s.game.vehicle_id())
    var name:="ЛЕВЫЙ СТИК"
    var a:=center
    var b:=center
    var marker:=true
    if level>=0.:
        name=("ШАГ  " if rotor else "ТЯГА  ")+"%d%%"%roundi(level*100)
        s.draw_line(center-Vector2(0,55.),center+Vector2(0,55.),FAINT,6.,true)
        for i in 11:
            var y:=center.y+54.-i*10.8
            var n:=12. if i%5==0 else 6.
            for d in [-1.,1.]:s.draw_line(Vector2(center.x+15.*d,y),Vector2(center.x+d*(15.+n),y),DIM,1.,true)
        b.y+=54.-level*108.
        a.y+=45. if level>.5 else -45.
        var pos:=a.lerp(b,v)
        s.draw_rect(Rect2(pos-Vector2(21.,6.),Vector2(42.,12.)),AMBER)
        marker=false
    elif cue in ["right","left","pedal_center"]:
        name="ПЕДАЛИ"
        s.draw_line(center-Vector2(55.,0),center+Vector2(55.,0),FAINT,3.,true)
        for i in range(-5,6):
            var p:=center+Vector2(i*11.,0)
            s.draw_line(p-Vector2(0.,6.),p+Vector2(0.,6.),DIM,1.)
        b.x+=-50. if cue=="left" else 50. if cue=="right" else 0.
    elif cue in ["acro","gear","flap","brake"]:
        name="НАЖМИ" if cue!="brake" else "УДЕРЖИВАЙ"
        var label:="ВИСЕНИЕ" if cue=="acro" else "ТОРМОЗ" if cue=="brake" else "НАБОР" if rotor else "ШАССИ"
        var button:=Rect2(center-Vector2(66.,29.),Vector2(132.,58.))
        Deck.panel(s,button,v>.5,v>.7,false,8.,6.)
        s.txt(button.position.x,center.y+6.,label,18,AMBER if v>.5 else PAPER,755,true,button.size.x,MID)
        marker=false
    else:
        for i in 4:
            var v1:=Vector2.from_angle(PI*i*.5)
            s.draw_line(center+v1*15.,center+v1*55.,FAINT,1.,true)
        s.draw_circle(center,56.,Color("96afcb88"),false,1.5,true)
        b+=Cues.stick(cue,s.game.invert)*46.
    if marker:
        _arrow(s,a,b)
        s.draw_circle(b,13.,AMBER,false,1.5,true)
        s.draw_circle(a.lerp(b,v),8.,PAPER,true,-1.,true)
    s.txt(r.position.x,r.end.y-5.,name,15,AMBER,670,true,r.size.x,MID)

func draw(s):
    if example.active:
        example.draw(s,self)
        return
    var g=s.game
    var aero=g.up.aero
    var id:int=g.vehicle_id()
    var mid:float=(s.left+s.right)*.5
    var span:=minf(1460.,float(s.right-s.left)-56.)
    var l:=mid-span*.5
    var r:=mid+span*.5
    var top:float=s.cy-360.
    var left_width:=clampf(span*.28,305.,393.)
    var x:=l+left_width+22.
    var w:=r-x
    var y:=top+97.
    s.fade(Rect2(Vector2.ZERO,s.size),Color("182634"),Color("060d15"))
    s._keycap(Rect2(l,top+18.,109.,54.),"back","‹   НАЗАД",false,17)
    _fit(s,l+132.,top+59.,"ШКОЛА ПИЛОТАЖА",span-(703. if example_available else 500.),33,PAPER,true)
    if example_available:
        s._keycap(Rect2(r-541.,top+18.,246.,54.),"watch_step","СМОТРЕТЬ ПРИМЕР",false,17,"play")
    if g.phase=="menu":
        s._keycap(Rect2(r-279.,top+18.,279.,54.),"plane_select",g.vehicle_name()+"    /    АНГАР",false,18)
    else:s.txt(r-278.,top+55.,g.vehicle_name(),22,AMBER,770,true,278.,END)
    s.draw_line(Vector2(l,top+85.),Vector2(r,top+85.),FAINT)
    _list(s,Rect2(l,y,left_width,519.))
    var banner:=Rect2(x,y,w,124.)
    s.draw_rect(banner,INK)
    var slice:=Vector2(s.PLATE.get_size())
    s.draw_texture_rect_region(s.PLATE,banner,Rect2(0.,slice.y*.46,slice.x,slice.x*124./w),Color(.74,.8,.86,.54))
    s.fade(banner,Color("09111df6"),Color("09111d6f"),false)
    s.shop.picture(s,Rect2(r-219.,y+5.,205.,91.),id)
    _fit(s,x+21.,y+43.,Course.TITLES[ex].to_upper(),w-225.,31,PAPER,true)
    _fit(s,x+22.,y+76.,Cues.SUMMARY[ex],w-230.,18,PAPER)
    var initial_speed:=roundi(Course.entry_speed(id,ex)*3.6)
    var initial_height:=Course.entry_height(ex)
    var info:="Старт   %d км/ч    /    %d м"%[initial_speed,initial_height]
    if ex==7:info+=" и выше"
    if ex==6:info+="    /    ВПП 0%d"%(clampi(aero.prefs.get("field",0),0,2)+1)
    _fit(s,x+22.,y+108.,info,w-46.,17,AMBER)
    var line_y:=y+134.
    var margin:=174.
    for i in 4:
        var k:="read_"+str(i)
        var item:=Rect2(x,line_y+82.*i,w-margin-8.,79.)
        var p:=item.position
        var on:=i==step
        var width:=item.size.x-79.
        s.zone(k,item)
        s.draw_rect(item,METAL if on or s.down==k else INK)
        if on:s.draw_rect(Rect2(p,Vector2(3.,79.)),AMBER)
        s.txt(x+15.,p.y+35.,"%02d"%(i+1),22,AMBER if on else DIM,750,true)
        var label:=Cues.phrase(Cues.LABEL[ex][i],g.invert)
        var explanation:=Cues.phrase(Cues.EXPLAIN[ex][i],g.invert)
        if _fixed and ((ex==6 and i==1) or (ex==7 and i==2)):
            label="Сохраняй прямой заход"
            explanation="У этого самолёта шасси закреплены. Следи за осью полосы."
        _fit(s,x+57.,p.y+30.,label,width,20,AMBER if on else PAPER)
        _fit(s,x+57.,p.y+58.,explanation,width,16,DIM)
    var pad:=Rect2(r-margin,line_y,margin,325.)
    s.draw_rect(pad,INK)
    s.txt(pad.position.x,line_y+33.,"ШАГ  %d / 4"%(step+1),16,DIM,690,true,margin,MID)
    var cue:String=Cues.CUES[ex][step]
    if _fixed and cue=="gear":cue="center"
    _demo(s,Rect2(pad.position+Vector2(6.,48.),Vector2(margin-12.,164.)),cue)
    for j in 2:
        var k:="step_back" if j==0 else "step_ahead"
        var button:=Rect2(pad.position.x+9.+j*81.,pad.end.y-69.,75.,56.)
        s._keycap(button,k,"")
        s.ico("chevron-left" if j==0 else "chevron-right",button.get_center().x,button.get_center().y,25.)
    var score:int=aero.prefs.get(Course.key(id,ex),0)
    var stars:=Course.grade(score)
    if aero.training and ex==aero._exercise and aero.instructor.settled and aero.instructor.bad:
        _fit(s,x+3.,y+499.,"Шаг %d. "%(aero.instructor.index+1)+aero.instructor.reason,w-6.,17,AMBER)
    else:
        _fit(s,x+3.,y+499.,"Лучший результат   %d / 100"%score if score else "Первая попытка",w*.46,17,DIM)
        _fit(s,x+w*.44,y+499.,"За новую звезду   +25 XP    +50 G" if stars<3 else "Получены все 3 звезды",w*.56,17,AMBER,false,END)
    var bottom:=top+635.
    if g.phase=="menu" or aero.training:
        var slow:bool=aero.prefs.get("slow",false)
        s._keycap(Rect2(l,bottom,left_width,62.),"time","ЗАМЕДЛЕНИЕ     ×0,45" if slow else "ОБЫЧНОЕ ВРЕМЯ     ×1",false,18)
        if g.paused:
            var retry:bool=ex!=aero._exercise or aero.instructor.settled
            s._keycap(Rect2(x,bottom,w*.49,62.),"practice","ПОВТОРИТЬ УРОК" if ex==aero._exercise else "НАЧАТЬ ДРУГОЙ УРОК",retry,18)
            s._keycap(Rect2(x+w*.51,bottom,w*.49,62.),"resume","ПРОДОЛЖИТЬ ПОЛЁТ",not retry,19)
        else:
            s._keycap(Rect2(x,bottom,w*.37,62.),"exam","БЕЗ ПОДСКАЗОК",false,18)
            s._keycap(Rect2(x+w*.37+14.,bottom,w*.63-14.,62.),"practice","НАЧАТЬ С ИНСТРУКТОРОМ",true,21)
    else:
        _fit(s,l,bottom+38.,"Чтобы начать тренировку, открой школу из главного меню.",span-371.,18,DIM)
        s._keycap(Rect2(r-341.,bottom,341.,62.),"resume","ПРОДОЛЖИТЬ ПОЛЁТ",true,20)
