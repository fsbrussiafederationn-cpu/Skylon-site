extends "res://airfield/ramp_crew.gd"
## Stopped at the airfield: one completed game slot per minute of play.
## There is no wall clock, background reward, mid-flight refill or save data.
const SECONDS:=60.
const EXIT_TIME:=6.
var active:=false
var elapsed:=0.
var _away:=0.
var _service_capacity:=0
var _initial:=0
var _previous:=Vector3.ZERO
var _truck_exit:=Vector3.ZERO
var _end_tip:=Vector3.ZERO
var _workers:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var _stop:=PARK
var view:=0.
var status:=""
var _last_time:=-1

func _at_rest(g)->bool:
    return g.phase=="runway" and not g.player.airborne and g.player.speed<=.16 and g.throttle<.03 and g._at_base(g.player.position)

func _start(g,wing):
    var p=g.player
    transform=Transform3D(Basis(Y,-p.heading),p.position)
    active=true
    _initial=wing.count
    prepare(wing)
    _service_capacity=wing.capacity
    _last_time=-1
    elapsed=0.
    _away=0.
    _stop=PARK
    # Prefer the empty side of a parking bay. The little vignette does not
    # add collision shapes, lights, shadow maps or another render viewport.
    _distance=27.
    for sign_x in [1.,-1.]:
        var at:Vector3=transform*_stop
        var a:Vector3=transform*(_stop+X*sign_x*27.)
        if not g.region_world.hit_structure(at,a):
            _distance=27.*sign_x
            break
    truck.rotation.y=signf(_distance)*PI*.5
    _stop.x=PARK.x*signf(_distance)
    _previous=Vector3.ZERO
    show()
    _pose(wing,0.)
    reset_physics_interpolation()

func _move_tip(target:Vector3):
    var root:Vector3=truck.transform*SWIVEL
    var joint:=root.lerp(target,.61)
    _link(_arm,root,joint)
    _link(_slider,joint,target)
    _cap.position=target
    _end_tip=target

func _pose(wing,t:float):
    var first:bool=wing.count==_initial
    var to_go:int=wing.capacity-wing.count
    truck.position=_stop+X*_distance*(1.-smoothstep(0.,8.,t)) if first else _stop
    _lamp.rotation.y=t*4.
    _lamp.position.x=.53*cos(t*5.)
    var picked:=t>=16.
    var taken:=smoothstep(16.,22.,t)
    var sweep:=smoothstep(21.,35.,t)
    var delivery:=smoothstep(36.,43.,t)
    var exchange:=smoothstep(45.,56.,t)
    var handoff:=smoothstep(55.,60.,t)
    var source:Vector3=truck.transform*BAYS[to_go-1]
    var anchor:Vector3=wing.slots[wing.count]
    var side:=signf(anchor.x)
    var edge:=Vector3(8.7*side,.78,anchor.z)
    var high:=Vector3(edge.x,3.8,edge.z)
    var tip:Vector3=source+Y*1.72
    var travelling:=source.lerp(source+Y*(3.74-source.y),taken)
    travelling=travelling.lerp(high,sweep)
    travelling.z+=sin(sweep*PI)*2.
    travelling.x+=side*4.*sin(sweep*PI)
    travelling=travelling.lerp(edge,delivery)
    var trolley_pos:=edge.lerp(Vector3(anchor.x,edge.y,anchor.z),exchange)
    _cart.visible=t>=30.
    _cart.position=Vector3(trolley_pos.x,0,trolley_pos.z+6.*(1.-smoothstep(30.,39.,t)))
    var artwork:=trolley_pos.lerp(anchor,handoff) if t>=43. else travelling
    if t<57.:
        _cart.scale.y=1.
    else:
        _cart.scale.y=1.-.12*smoothstep(57.,60.,t)
        _cart.position.z+=smoothstep(57.,60.,t)*3.25
    _lift(wing.key_at(wing.count))
    mobile.visible=picked
    mobile.transform=Transform3D(Basis(Y,truck.rotation.y*(1.-sweep)).scaled(Vector3.ONE*Wing.SCALE),artwork)
    var count:=to_go-int(picked)
    _truck_stores.counts(count-_cargo_mix[count],_cargo_mix[count])
    var folded:Vector3=truck.transform*FOLDED
    var arrival:=smoothstep(7. if first else .5,15.,t)
    var lift:=folded.lerp(tip,arrival)
    lift.y+=sin(arrival*PI)*1.67
    if picked:
        lift=Vector3(travelling.x,3.6+1.93*taken,travelling.z)
        lift.y+=sin(sweep*PI)*1.3
        lift=lift.lerp(folded,smoothstep(46.,58.,t))
    _move_tip(lift)
    _cord.visible=t>14. and t<46.
    if _cord.visible:
        var w:=smoothstep(14.,16.,t)*(1.-smoothstep(43.,46.,t))
        _link(_cord,lift,lift.lerp(travelling+Y*.16,w))
    for j in 2:
        var off:float=SIDES[j]*1.18
        var from:=_stop+Vector3(-2.2*signf(_distance),0.,-2.-j*.83)
        if not first:from=_previous+Vector3(side*1.01,0,off)
        var wait:=Vector3(3.55*side+j*.96,0,10.65)
        var path:=smoothstep(6.7 if first else 0.,17.,t)
        var at:=from.lerp(wait,path)
        var walk:=smoothstep(18.,36.,t)
        var stage:=Vector3(trolley_pos.x+side*1.05,0,trolley_pos.z+off)
        at=at.lerp(stage,walk)
        at.x+=1.4*side*sin(walk*PI)
        var stride:=maxf(maxf(sin(path*PI),sin(walk*PI)),sin(exchange*PI))*sin(t*8.+j*.8)
        var gesture:=smoothstep(32.,43.,t)*(.88+.12*sin(t*4.+j))*(1.-smoothstep(56.,60.,t))
        crew[j].visible=not first or t>=6.7
        _shadows[j].visible=crew[j].visible
        _worker(j,at,artwork if walk>.1 else wait+Vector3(0,0,-1),stride,gesture)

func _exit():
    active=false
    _away=EXIT_TIME
    elapsed=0.
    _truck_exit=truck.position
    _end_tip=_cap.position
    for i in 2:_workers[i]=crew[i].position
    _cart.hide()
    mobile.hide()
    _cord.hide()

func _depart(dt:float):
    _away=maxf(0.,_away-dt)
    var f:=1.-_away/EXIT_TIME
    truck.position=_truck_exit-X*_distance*smoothstep(.31,1.,f)
    var folded:Vector3=truck.transform*FOLDED
    _move_tip(_end_tip.lerp(folded,smoothstep(0.,.31,f)))
    for i in 2:
        var stop:=_truck_exit+Vector3(i,0.,-2.)
        var w:=smoothstep(0.,.71,f)
        var at:=_workers[i].lerp(stop,w)
        _worker(i,at,stop,sin(w*PI)*sin(f*36.),0.)
        if w>.998:
            crew[i].hide()
            _shadows[i].hide()
    if _away<=0.:hide()

func tick(g,dt:float):
    if g.paused or dt<=0.:return
    var wing=g.craft.wing
    if not wing:return
    var parked:bool=wing.count<wing.capacity and _at_rest(g) and not wing.broken
    view=move_toward(view,float(parked or _away>3.),dt*.55)
    if not parked:
        if active:
            _exit()
            g._say("Обслуживание прервано   ·   %d/%d"%[wing.count,wing.capacity])
        if _away>0.:_depart(dt)
        return
    if not active or wing.capacity!=_service_capacity:_start(g,wing)
    elapsed+=dt
    while elapsed+1e-7>=SECONDS and wing.count<wing.capacity:
        _previous=wing.slots[wing.count]*Vector3(1.,0.,1.)
        elapsed=maxf(0.,elapsed-SECONDS)
        wing.complete()
        g.sound.cue("select")
        _last_time=-1
        if wing.count>=wing.capacity:
            _truck_stores.fill(0,true)
            _exit()
            g._say("Борт готов   ·   %d/%d"%[wing.capacity,wing.capacity])
            return
    var sec:=ceili(SECONDS-elapsed-.0000001)
    if sec!=_last_time:
        _last_time=sec
        status="ОБСЛУЖИВАНИЕ    %d/%d   ·   %d:%02d"%[wing.count,wing.capacity,sec/60,sec%60]
    _pose(wing,elapsed)

func paint(h,y:float):
    var w:=minf(376.,h._reserved[1].size.x)
    var box:=Rect2(h._area.get_center().x-w*.5,y-25.,w,50.)
    h._plate(box,h.GOLD)
    h._text(status,box.get_center()-Vector2(0,3.),18,h.GOLD)
    var a:=box.position+Vector2(19.,42.)
    var width:=w-38.
    h.draw_line(a,a+Vector2.RIGHT*width,h.EDGE,3.)
    h.draw_line(a,a+Vector2.RIGHT*width*elapsed/SECONDS,h.GOLD,3.)
