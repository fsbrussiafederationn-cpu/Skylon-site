extends RefCounted
## Small cockpit drawer. It never pauses flight or steals fingers already
## holding stick/throttle. The silhouette is also the exit and camera return.
const Fleet=preload("res://fleet/catalog.gd")
const S=preload("res://sortie/spars.gd")
const TABS:=["БОРТ","АВАРИЯ","СВЯЗЬ"]
const OK:=Color("96e2bf")
const DIM:=Color("acc6d9")
const FOG:=Color("edf5fb")
const WARN:=Color("f7c677")
const BAD:=Color("ff876f")
const EDGE:=Color("517080")
const BG:=Color("091825fe")
const TOUCH:=Color("23394cf5")
const WIDTH:=356.
const HEIGHT:=346.
var g
var page:=0
var inspect:=-1
var _focus:=-1
var blend:=0.
var _old_fov:=0.
var _confirm:=0.
var _info:=""
var _ttl:=0.
var _side:=0
var rect:=Rect2()
var scale:=1.
var keys:Dictionary={}
var _cache_key:=Vector3.ZERO
var _poll:=0.
var _lines:Array[String]=[]

func setup(context):
    g=context
    _lines.resize(12)

func layout(h):
    var safe:Rect2=h._area
    var u:=minf(h._unit,minf((safe.size.y-108.)/HEIGHT,(safe.size.x*.53)/WIDTH))
    var size:=Vector2(WIDTH,HEIGHT)*u
    var seat:Rect2=h._buttons.get("status",Rect2(safe.position,Vector2.ZERO))
    var c:=seat.get_center()
    var x:=safe.position.x+safe.size.x*.195 if c.x<safe.get_center().x else safe.end.x-safe.size.x*.195-size.x
    var y:=safe.get_center().y-size.y*.5
    x=clampf(x,safe.position.x+3.,safe.end.x-size.x-3.)
    y=clampf(y,safe.position.y+2.,safe.end.y-size.y-2.)
    var box:=Rect2(Vector2(x,y).round(),size)
    var id:=Vector3(box.position.x,box.position.y,float(page)+u*.2)
    if _cache_key==id:return
    _cache_key=id
    rect=box
    scale=u
    keys.clear()
    button("close",304,0,52,43)
    for i in 3:button("tab"+str(i),8+i*114,43,112,43)
    match page:
        0:
            button("port",12,91,163,53)
            button("starboard",181,91,163,53)
            button("minus",12,286,80,48)
            button("neutral",98,286,160,48)
            button("plus",264,286,80,48)
        1:
            button("release",12,158,332,51)
            button("putout",12,216,332,51)
            button("bail",12,273,332,54)
        2:
            button("tower",12,132,332,54)
            button("left_check",12,231,163,52)
            button("right_check",181,231,163,52)

func button(key:String,x:float,y:float,w:float,height:float):
    keys[key]=Rect2(rect.position+Vector2(x,y)*scale,Vector2(w,height)*scale)

func hit(h,point:Vector2)->String:
    if g.condition.expanded<=0.:return ""
    layout(h)
    if not rect.has_point(point):return ""
    for k in keys:
        if keys[k].has_point(point):return "panel/"+k
    return "panel/hold"

func toggle():
    _confirm=0.
    if inspect>=0:
        inspect=-1
        g.condition.expanded=0.
        return
    page=0
    g.condition.expanded=0. if g.condition.expanded>0. else 14.
    _poll=0.

func silhouette(h,point:Vector2):
    var r:Rect2=h._buttons.status
    var offset:float=(point.x-r.get_center().x)/r.size.x
    if inspect>=0 or absf(offset)<.21 or g.condition.expanded>0.:
        g.action("status")
    else:
        focus(int(offset>0.))

func focus(i:int):
    g.condition.expanded=0.
    if inspect==i:
        inspect=-1
        return
    if blend<.001:_old_fov=g.camera.fov
    _focus=i
    inspect=i
    _side=i
    g._say(("Правое" if i else "Левое")+" крыло · коснись схемы для возврата")

func tell(text:String):
    _info=text
    _ttl=3.5
    _poll=0.

func press(key:String):
    var h=g.sortie.live.health
    var tower=g.sortie.live.support
    g.condition.expanded=14.
    _ttl=0.
    _poll=0.
    _cache_key=Vector3.ZERO
    if key!="bail":_confirm=0.
    match key:
        "close":toggle()
        "tab0","tab1","tab2":page=int(key[-1])
        "port","starboard":focus(int(key=="starboard"))
        "minus":h.adjust(-1)
        "plus":h.adjust(1)
        "neutral":h.adjust(0)
        "putout":tell(h.extinguish())
        "release":tell(h.gravity_release())
        "tower":
            tower.call_tower()
            tell("Приоритет активен" if tower.priority else "Полоса в общем режиме" if tower.connected() else "Радиостанция повреждена")
        "left_check","right_check":
            tower.request(int(key=="right_check"))
            tell(tower.report if tower.side>=0 else "Нет связи или недостаточно высоты")
        "bail":
            if not Fleet.jet(g.vehicle_id()):tell("На борту нет катапульты")
            elif not g.player.airborne:tell("Катапульта заблокирована на стоянке")
            elif _confirm>0.:
                _confirm=0.
                g.condition.expanded=0.
                g.action("eject")
            else:_confirm=3.25

func tick(dt:float):
    _poll-=dt
    _ttl=maxf(0.,_ttl-dt)
    _confirm=maxf(0.,_confirm-dt)
    if g.condition.expanded<=0.:_confirm=0.
    if inspect>=0 and (g.hud.looking or g.phase=="end" or g.hud._watching()):inspect=-1
    blend=move_toward(blend,1. if inspect>=0 else 0.,dt*3.1)
    if blend==0.:_focus=-1

func glance(normal:Vector2)->Vector2:
    if _focus<0 or g.distance_mode!=2:return normal
    var extent:=1.91 if Fleet.rotor(g.vehicle_id()) else 2.405 if Fleet.jet(g.vehicle_id()) else 1.88
    var peek:=Vector2(-extent if _focus else extent,.065)
    var hull=g.sortie.live.sections.bodies.get(g.player)
    if hull and hull.pieces[1+_focus].mesh:
        # Fixed in aircraft coordinates, even after the piece falls away.
        var aim:Vector3=hull.skin.to_global(hull.pieces[1+_focus].get_aabb().get_center())
        var local:Vector3=g.player.to_local(aim)-g.cabin.eye()
        var pitch:=atan2(-local.y,Vector2(local.x,local.z).length())
        peek=Vector2(atan2(-local.x,-local.z),pitch-.14+.02)
        if Fleet.jet(g.vehicle_id()):peek.x+=.053 if _focus else -.053
    return normal.lerp(peek,smoothstep(0.,1.,blend))

func camera():
    if _focus<0 or g.distance_mode==2 or blend<=0.:return
    var p=g.player
    var cam:Camera3D=g.camera
    var s:float=1. if _focus else -1.
    var w:float=Fleet.SPAN[g.vehicle_id()]*.5
    if Fleet.rotor(g.vehicle_id()):w=4.
    var u:=maxf(w,4.)
    var center:Vector3=p.to_global(Vector3(w*s*.50,2.,w*.28))
    var pos:Vector3=p.to_global(Vector3(u*s*.78,2.+u*1.03,u*1.01))
    pos.y=maxf(pos.y,g._ground(pos)+1.2)
    var aim:=(center-pos).normalized()
    if aim.length_squared()<.2:return
    var basis:=Basis.looking_at(aim,p.basis.y if absf(aim.dot(p.basis.y))<.97 else p.basis.x)
    var k:=smoothstep(0.,1.,blend)
    cam.transform=cam.transform.interpolate_with(Transform3D(basis,pos),k)
    cam.fov=lerpf(_old_fov,46.,k)

func _cell(h,k:String,title:String,c:Color=FOG,lit:=false,px:=16.):
    var b:Rect2=keys[k]
    h.draw_rect(b,Color("3b362e") if lit else TOUCH)
    if lit:h.draw_rect(b,c,false,1.15)
    h._caption(title,b.get_center(),px,c,b.size.x-12.*scale,true)

func _at(h,value:String,x:float,y:float,span:float,ink:=FOG,px:=15.,strong:=false):
    h._caption(value,rect.position+Vector2(x,y)*scale,px,ink,span*scale,strong)

func _tone(pct:float)->Color:
    return BAD if pct<=30. else WARN if pct<80. else OK

func _read(ops):
    var sys=ops.health
    var a=g.condition.integrity
    var x=sys.parts
    for i in 2:
        var cut:bool=sys.spar.missing(i)
        var degrees:int=sys.degrees(i)
        _lines[i]=("ПРАВ. " if i else "ЛЕВ. ") + ("ОТРЫВ" if cut else "%d%%   /   %d°"%[roundi(a[i+1]),degrees])
    var drive:String="%d%%    %d%%"%[roundi(a[4]),roundi(a[5])] if S.twin(ops.vehicle) else "%d%%"%roundi(a[4])
    _lines[2]="Двиг.   "+drive
    _lines[3]="Хвост   %d%%"%roundi(a[3])
    _lines[4]="Приводы   %d%%"%roundi(x[1])
    _lines[5]="Кабина   %d%%"%roundi(100.-minf(100.,sys.spar.wear[S.WINDOW]))
    _lines[6]="РЛС   "+("%d%%"%roundi(maxf(0.,100.-sys.spar.wear[S.DISH])) if sys.radar_on() else "отказ") if ops.sensors.equipment() else "РЛС   —"
    _lines[7]="Сеть   %d%%"%roundi(x[4])
    var minutes:int=sys.fuel_time()
    _lines[8]=("%s   %d%%"%["Течь" if sys.leak>0. else "Бак",roundi(g.dynamics.fuel*100.)])+("  ~%d:%02d"%[minutes/60,minutes%60] if minutes>=0 else "")
    _lines[9]="Пожаротушение    ×%d"%sys.extinguishers
    _lines[10]=sys.spar.diagnosis()
    _lines[11]="ТРИМ   %+.0f%%"%(sys.manual_trim*100.)
    _poll=.16

func paint(h):
    if g.condition.expanded<=0.:return
    layout(h)
    var ops=g.sortie.live
    var sys=ops.health
    var tower=ops.support
    if _poll<=0.:_read(ops)
    var at:=rect.position
    h.draw_rect(rect,BG)
    h.draw_rect(rect,EDGE,false,1.1)
    h.draw_rect(Rect2(at,Vector2(45.*scale,2.4)),WARN)
    _at(h,"СИСТЕМЫ   /   "+Fleet.NAMES[ops.vehicle],147,21,266,FOG,18.,true)
    h._caption("×",keys.close.get_center(),25.,DIM)
    for i in 3:
        var key:String="tab"+str(i)
        var r:Rect2=keys[key]
        h._caption(TABS[i],r.get_center(),15.,WARN if page==i else DIM,r.size.x-5.,true)
        h.draw_rect(Rect2(Vector2(r.position.x,r.end.y-2.),Vector2(r.size.x,2.)),WARN if page==i else EDGE)
    if page==0:
        _cell(h,"port",_lines[0],_tone(g.condition.integrity[1]))
        _cell(h,"starboard",_lines[1],_tone(g.condition.integrity[2]))
        for i in 6:
            _at(h,_lines[i+2],93.+(i%2)*170.,162.+floori(i*.5)*26.,161.,DIM,16.)
        _at(h,_lines[8],178,238,320,BAD if sys.leak>0. else DIM,15.)
        _at(h,_lines[10],178,267,328,WARN if sys.spar.total else OK,15.,true)
        _cell(h,"minus","−",FOG,false,25.)
        _cell(h,"neutral",_lines[11],WARN if sys.manual_trim else DIM)
        _cell(h,"plus","+",FOG,false,23.)
    elif page==1:
        _at(h,_info if _ttl>0. else ("Давление в норме" if not sys.jammed_gear else "Нет давления в приводе"),178.,105.,328.,WARN if _ttl>0. or sys.jammed_gear else DIM,15.)
        for k in 3:
            var i:int=[0,2,1][k]
            var broken:bool=(sys.damaged_leg & (1<<i))!=0
            var locked:bool=(sys.locks & (1<<i))!=0
            var text:String=["Л","П","Нос"][i]+("  отказ" if broken else "  замок" if locked else "  —")
            _at(h,text,67.+111.*k,135.,100.,BAD if broken else OK if locked else DIM,16.,true)
        _cell(h,"release","Резервный выпуск шасси" if not sys.released else "Резервный выпуск включён",WARN if sys.jammed_gear else FOG)
        _cell(h,"putout",_lines[9],BAD if sys.burning else FOG,sys.burning)
        _cell(h,"bail","ПОВТОРИ ДЛЯ ВЫХОДА" if _confirm>0. else "Катапультирование" if Fleet.jet(ops.vehicle) else "Без катапульты",BAD if Fleet.jet(ops.vehicle) else DIM,_confirm>0.)
    else:
        _at(h,"Связь   %d%%"%roundi(sys.parts[2]),178,109,325,OK if tower.connected() else BAD,17.)
        _cell(h,"tower","Отменить приоритет" if tower.priority else "Запросить приоритет на ВПП",WARN if tower.priority else FOG,tower.priority)
        _at(h,"ОСМОТР ВЕДОМЫМ",178.,210.,300,DIM,15.,true)
        _cell(h,"left_check","Слева")
        _cell(h,"right_check","Справа")
        _at(h,_info if _ttl>0. else tower.report if not tower.report.is_empty() else "Ведомый доложит о видимых повреждениях",178.,307.,322.,WARN if _ttl>0. else DIM,15.)
