extends RefCounted
## Sectional arcade integrity display. Not a real diagnostic or a second life bar.
const LABELS:=["Корпус","Левое крыло","Правое крыло","Хвост","Двигатель Л","Двигатель П","Шасси"]
const EDGE:=Color("0b1725ea")
const COLD:=Color("c9d6dfff")
const HOT:=Color("ffb735")
const FAIL:=Color("f45f43")
var integrity:=[100.,100.,100.,100.,100.,100.,100.]
var pulse:=0.
var changed:=-1
var expanded:=0.
var _parts:Array=[]
var kind:=-1
var _stress:=0.
var _forced:=0.
var history:Array=[]
var elapsed:=0.
var effects:=false
var cracked:=false
var _repairing:=false
var _parked:=false
var _damage_taken:=false
var _wear:=Vector4.ZERO
var _wear_grade:=-1
var _fault_time:=0.
var _stall_time:=0.
var _heat_time:=0.
const PAD:=Vector2(86.,1380.)

func _note(text:String):
    history.push_front(["%02d·%02d"%[int(elapsed)/60,int(elapsed)%60],text])
    if history.size()>48:history.pop_back()

func standing_at(pos:Vector3)->bool:
    return absf(pos.x-PAD.x)<=16. and absf(pos.z-PAD.y)<=12.

func decorate(host:Node3D):
    # A painted maintenance bay on the existing taxi spur, no collidable posts.
    var batch:=MultiMesh.new()
    batch.transform_format=MultiMesh.TRANSFORM_3D
    batch.mesh=BoxMesh.new()
    batch.instance_count=13
    var plate:=MultiMeshInstance3D.new()
    plate.multimesh=batch
    plate.position=Vector3(PAD.x,.148,PAD.y)
    plate.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var colour:=StandardMaterial3D.new()
    colour.albedo_color=Color("f2bb36")
    colour.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    plate.material_override=colour
    host.add_child(plate)
    var marks:=[[Vector3(32.,.014,.33),Vector3(0.,0.,12.)],[Vector3(32.,.014,.33),Vector3(0.,0.,-12.)]]
    for sign_ in [-1,1]:
        for end_ in [-1,1]:
            marks.append([Vector3(.32,.016,7.),Vector3(16.*sign_,0.,8.5*end_)])
        marks.append([Vector3(2.,.016,6.),Vector3(4.*sign_,0.,0.)])
        marks.append([Vector3(2.,.016,1.),Vector3(4.*sign_,0.,4.6)])
        marks.append([Vector3(2.,.016,1.),Vector3(4.*sign_,0.,-4.6)])
    marks.append([Vector3(8.,.017,1.),Vector3.ZERO])
    for i in marks.size():
        batch.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(marks[i][0]),marks[i][1]))

func _repair(dt:float):
    if integrity.min()>=100.:
        _repairing=false
        return
    if not _repairing:
        _note("Обслуживание начато")
        _repairing=true
    for i in integrity.size():integrity[i]=minf(100.,integrity[i]+dt*8.)
    if integrity.min()>=100.:
        _repairing=false
        cracked=false
        _note("Состояние восстановлено")

func _air_wear(p,dt:float):
    # Rare arcade wear events in a voluntary challenge only. Brief acrobatics
    # and standard missions remain unaffected.
    if not effects:return
    var stress_turn:bool=p.stalled and absf(p.roll)>.32 and p.velocity.y< -4.
    _stall_time=clampf(_stall_time+dt*(1. if stress_turn else -1.5),0.,7.)
    if _stall_time>6.:
        mark(1 if p.roll<0. else 2,12.,"Перегрузка")
        _stall_time=0.
    _heat_time=clampf(_heat_time+dt*(1. if p.engine>.985 else -1.4),0.,90.)
    if _heat_time>=88.:
        mark(4,17.,"Длительная тяга")
        if kind!=2:mark(5,17.,"Длительная тяга")
        _heat_time=0.
    _fault_time=clampf(_fault_time+dt*(1. if _forced>.9 else -2.),0.,8.)
    if _fault_time>=7.:
        mark(6,16.,"Нагрузка")
        _fault_time=0.

func apply(g):
    var p=g.player
    p.wing_bias=clampf((integrity[1]-integrity[2])*.0016,-.13,.13) if effects else 0.
    var worst:float=minf(integrity[4],integrity[5])
    p.engine_ceiling=.62+.38*smoothstep(0.,65.,worst) if effects else 1.
    g.dynamics.wear=1.-integrity[6]*.01 if effects else 0.
    var worn:=Vector4(100.-integrity[0],100.-integrity[1],100.-integrity[2],100.-integrity[3])*.01
    if _wear_grade!=g.effective_quality or not worn.is_equal_approx(_wear):
        if g.craft.has_method("set_wear"):g.craft.set_wear(worn)
        _wear=worn
        _wear_grade=g.effective_quality

func canopy(h):
    if not cracked:return
    # Fine fractures on the inside rim. The centre of vision stays clear.
    var scale_:float=h.size.y/720.
    var pivot:Vector2=Vector2(h.size.x*.5+float([417.,462.,284.][kind])*scale_,h.size.y*.32)
    pivot.x=minf(pivot.x,h._area.end.x-125.)
    if h._mini_rect.has_point(pivot):pivot.x=h._mini_rect.position.x-16.
    for branch in [[0,0,-12,-12,-23,-7,-45,-17,-65,-18],[-23,-7,-28,6,-45,15,-51,28],[-28,6,-59,3],[-45,-17,-49,-32,-77,-48],[-49,-32,-69,-27,-83,-35],[0,0,-9,16,-12,28,-33,45]]:
        var path:=PackedVector2Array()
        for i in range(0,branch.size(),2):
            path.append(pivot+Vector2(branch[i],branch[i+1])*scale_)
        h.draw_polyline(path,Color("1417239b"),2.,true)
        for i in path.size():path[i]+=Vector2(.6,-.8)
        h.draw_polyline(path,Color("deecff83"),1.,true)


func begin(which:int):
    integrity.fill(100.)
    history.clear()
    elapsed=0.
    effects=false
    cracked=false
    _damage_taken=false
    _repairing=false
    _parked=false
    _wear_grade=-1
    _wear=Vector4.ZERO
    _heat_time=0.
    _stall_time=0.
    _fault_time=0.
    pulse=0.
    expanded=0.
    _stress=0.
    _forced=0.
    changed=-1
    model(which)

func mark(part:int,amount:float,cause:="Контакт"):
    if amount<=0:return
    var prev:float=integrity[part]
    integrity[part]=maxf(0.,prev-amount)
    if integrity[part]<prev:
        changed=part
        _damage_taken=true
        _note("%s · %s %d%%"%[cause,LABELS[part],roundi(integrity[part])])
        pulse=2.4

func impact(side:float,remaining:int):
    var which:=1 if side<0. else 2
    mark(0,22.)
    mark(3,14.)
    if remaining<=1:
        mark(4 if kind==2 or which==1 else 5,57.)
    mark(which,42. if remaining==2 else 68.)

func tick(g,dt:float):
    elapsed+=dt
    pulse=maxf(0.,pulse-dt)
    expanded=maxf(0.,expanded-dt)
    if g.player.airborne:
        if _repairing:
            _note("Обслуживание прервано")
            _repairing=false
        _air_wear(g.player,dt)
        if g.player.stalled:_stress=minf(_stress+dt,1.)
        else:_stress=move_toward(_stress,0.,dt)
        _forced=move_toward(_forced,1. if g.kind!=2 and g.player.gear>.2 and g.player.speed>g.player.takeoff_speed*2.7 else 0.,dt)
    else:
        _forced=0.
        _stress=0.
        if g.last_air and g.dynamics!=null and absf(g.dynamics.touchdown_rate)>4.:
            mark(6,minf(64.,absf(g.dynamics.touchdown_rate)*6.),"Посадка")
            if g.dynamics.touchdown_rate>4.5:cracked=true
        _parked=effects and standing_at(g.player.position) and g.player.speed<.35 and g.throttle<.05
        if _parked or (not effects and g.dynamics!=null and g.dynamics.refueling):
            _repair(dt)
        elif _repairing:
            _note("Обслуживание прервано")
            _repairing=false

func tint(id:int)->Color:
    var health:float=integrity[id]
    var c:=FAIL if health<=35. else HOT if health<80. else COLD
    if health<=0.: c=Color("202532")
    if _stress>.75 and id in [1,2] and health>=80.:c=Color("ffde86")
    if id==6 and _forced>=.8:c=HOT
    if id==changed and pulse>0.: c=c.lerp(Color.WHITE,.35*absf(sin(pulse*6.)))
    return c

func _piece(part:int,coords:Array,shade:=1.,mirror:=1.):
    var poly:=PackedVector2Array()
    for i in range(0,coords.size(),2):
        poly.append(Vector2(coords[i]*mirror,coords[i+1]))
    var border:=poly.duplicate()
    border.append(poly[0])
    _parts.append([part,poly,border,shade])

func model(which:int):
    if which==kind:return
    kind=which
    _parts.clear()
    if which==2:
        for s in [-1,1]:
            var w:=1 if s<0 else 2
            _piece(w,[4,-22,49,-18,51,-13,50,0,6,6],.97,s)
            _piece(w,[22,-5,50,-7,50,0,22,4],.66,s)
            _piece(w,[6,-33,54,-32,56,-27,55,-16,6,-13],.86,s)
            _piece(w,[28,-21,55,-21,55,-16,28,-15],1.,s)
            _piece(3,[3,34,19,39,22,45,19,51,2,49],.85,s)
        _piece(0,[-9,-39,9,-39,8,7,3,52,0,56,-3,52,-8,7])
        _piece(4,[-10,-39,-7,-45,7,-45,10,-39,10,-30,-10,-30],.75)
        _piece(0,[-5,-10,5,-10,4,7,0,12,-4,7],.4)
        _piece(4,[-27,-48,27,-48,23,-46,-22,-46],.8)
        return
    var alpha:=which==1
    for s in [-1,1]:
        var wing:=1 if s<0 else 2
        _piece(3,[8,33,26,43,29,53,8,50] if alpha else [8,30,27,42,27,52,8,48],.8,s)
        _piece(wing,[5,-31,17,-16,20,-7,46,19,46,30,12,25] if alpha else [5,-15,17,-10,42,16,42,29,12,25],.89,s)
        _piece(wing,[17,0,27,8,27,22,16,20],1.02,s)
        _piece(wing,[28,9,38,19,38,24,28,22],.96,s)
        _piece(wing,[16,20,38,24,38,29,16,26],.55,s)
        _piece(wing,[6,-30,18,-10,8,-14] if alpha else [5,-20,15,-18,15,-6,6,-8],.68,s)
        _piece(3,[12,25,17,22,20,41,15,45],.58,s)
        var engine:=4 if s<0 else 5
        _piece(engine,[3,12,13,9,13,42,10,49,5,49,3,43],.64,s)
        _piece(engine,[5,23,11,23,11,41,6,41],1.04,s)
        _piece(engine,[5,42,11,42,10,48,6,48],.37,s)
    _piece(0,[0,-58,4,-47,6,-23,12,-7,12,12,5,20,3,44,0,53,-3,44,-5,20,-12,12,-12,-7,-6,-23,-4,-47])
    _piece(0,[-3,-42,0,-46,3,-42,4,-30,0,-22,-4,-30],.39)
    _piece(0,[-2,-40,1,-42,2,-33,-2,-31],.91)
    _piece(0,[-6,0,6,0,5,9,-5,9],.77)

func paint(h,rect:Rect2,gear:float,preview:=false):
    var alpha:float=h._alpha("status")
    var center:=rect.get_center()
    var unit:=minf(rect.size.x/(115. if kind==2 else 98.),rect.size.y/128.)
    h.draw_set_transform(center,0.,Vector2.ONE*unit)
    for p in _parts:
        var c:=tint(p[0])
        var f:float=p[3]
        h.draw_colored_polygon(p[1],Color(c.r*f,c.g*f,c.b*f,.9*alpha))
        h.draw_polyline(p[2],Color(EDGE,alpha),1.2/unit,true)
    if h.has_method("_option6") and h._option6("symbol",true):
        var pos:=[Vector2(0,-29),Vector2(-24,4),Vector2(24,4),Vector2(0,39),Vector2(-8,24),Vector2(8,24),Vector2(0,5)]
        for idx in integrity.size():
            if integrity[idx]<80.:
                var at:Vector2=pos[idx]
                h.draw_circle(at,6.,Color("09131b"))
                if integrity[idx]>35.:
                    h.draw_line(at-Vector2(3,0),at+Vector2(3,0),Color.WHITE,2.)
                else:
                    h.draw_line(at-Vector2(3,3),at+Vector2(3,3),Color.WHITE,2.)
                    h.draw_line(at-Vector2(-3,3),at+Vector2(-3,3),Color.WHITE,2.)
    if gear>.03 or integrity[6]<80.:
        var col:=Color("91e5be") if gear>.98 else Color("f5bc63")
        if integrity[6]<80. or _forced>=.8:col=tint(6)
        for at in [Vector2(0,-16),Vector2(-12,10),Vector2(12,10)]:
            h.draw_circle(at,3.8,Color(EDGE,alpha),true,-1.,true)
            h.draw_circle(at,2.4,Color(col,alpha),true,-1.,true)
    h.draw_set_transform(Vector2.ZERO)
    if preview or expanded<=0:return
    var zone:Rect2=h._area
    var left:=center.x+rect.size.x*.54
    if left+202.>zone.end.x:left=center.x-rect.size.x*.54-202
    var top:=clampf(center.y-108,zone.position.y,zone.end.y-216)
    h._plate(Rect2(left,top,202,216))
    for j in LABELS.size():
        if j==5 and kind==2:continue
        var line:float=top+20+j*29
        h._text("Двигатель" if j==4 and kind==2 else LABELS[j],Vector2(left+72,line),15,Color.WHITE)
        h._text("%d%%"%int(integrity[j]),Vector2(left+164,line),15,tint(j))
