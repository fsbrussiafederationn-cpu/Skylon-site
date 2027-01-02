extends RefCounted
## Memory of one NPC. The search path receives only a stored observation,
## never the hidden player's current transform. Shared fixes retain their age.
const Awareness=preload("res://sortie/awareness.gd")
const Stores=preload("res://systems/air_stores.gd")
const DELAY:=[1.,.62,.39,.2]
const SEARCH:=[5.,7.,9.,12.]
const SIGHT:=[.73,.86,1.,1.1]
const RESET:=Vector3(0.,.12,0.)
enum Stage { PATROL, HOME, APPROACH, TAXI, WAIT, ROLL, CLIMB, HOLD }
var last:=Vector3.ZERO
var prior:=Vector3.ZERO
var age:=INF
var reaction:=0.
var seen:=false
var shared:=false
var link:=true
var leader:=-1
var role:=0
var risk:=0.
var fuel:=1.
var thermal:=6
var chaff:=6
var stage:=Stage.PATROL
var base:=Vector3.ZERO
var aim:=Vector3.ZERO
var elapsed:=0.
var approach_start:Transform3D
var broken:=false
var _refresh:=0.
var observations:=0
var _transit:=0.
var _home_course:=1.
var _distance:=0.
var _wave:=0.

func reset(_actor:Node3D):
    fuel=1.
    thermal=6
    chaff=6
    age=INF
    last=Vector3.ZERO
    prior=last
    reaction=0.
    stage=Stage.PATROL
    risk=0.
    elapsed=0.
    link=true
    seen=false
    shared=false
    leader=-1
    broken=false
    observations=0
    _refresh=0.
    role=0

func think(g,p,grade:int,dt:float,rng:RandomNumberGenerator):
    age+=dt
    shared=false
    seen=false
    leader=-1
    if stage!=Stage.PATROL or p.down>=0. or not p.node.visible or p.node.get_meta("team",1)==0:return
    var live=g.sortie.live
    if not live:return
    var at:Vector3=g.player.position
    var from:Vector3=p.node.position
    var dist:=from.distance_to(at)
    var sensors=live.sensors
    var id:=int(p.node.get_meta("vehicle_id",p.kind))
    var detected:=false
    if dist<9800. and g.player.airborne:
        var here:Vector3=p.node.to_local(at)
        var front:float=-here.z/maxf(1.,dist)
        var visual:bool=front>-.15-.14*grade and dist<sensors.sight_range(at,from)*SIGHT[grade]
        var has_radar:bool=id in Awareness.EQUIPPED and not broken and front>.17
        if has_radar:
            var size:=Awareness.silhouette(g.player,g.vehicle_id(),from,sensors.own_stores())
            var span:float=7500.*size*SIGHT[grade]
            has_radar=dist<span and (dist<span*.65 or rng.randf()<.52+p.skill*.35)
        if (has_radar or visual) and g.clear_view(from+p.node.basis.y*1.8,at+g.player.basis.y*1.8):
            detected=true
    if detected:
        reaction+=dt*(.87+.34*p.skill)
        if reaction>=DELAY[grade] or dist<625. or age<.37:
            prior=last if age<1. else at
            last=at
            observations+=1
            age=0.
            seen=true
    else:reaction=maxf(0.,reaction-dt*.76)
    # A pilot needs a warning receiver and enough time to react to the
    # current game effect. Unknown airborne actors cannot trigger this.
    var lit:bool=g.tag_target==g.traffic.bots.find(p.node) and id in Awareness.RECEIVER and not broken and Stores.radio(g.focus_ring.fired_key)
    risk=move_toward(risk,1. if lit and grade>=1 else 0.,dt*(1.15+.68*grade))

func receive(p,q,leader_id:int)->bool:
    if not link or broken or stage!=Stage.PATROL or p.down>=0. or q.down>=0.:return false
    var pilot=q.patrol
    if not pilot.link or pilot.broken or not pilot.seen or age<=pilot.age:return false
    if q.node.get_meta("team",1)!=p.node.get_meta("team",1) or p.node.position.distance_squared_to(q.node.position)>4600.*4600.:return false
    last=pilot.last
    prior=pilot.prior
    age=pilot.age
    shared=true
    leader=leader_id
    return true

func search(grade:int,i:int)->Vector3:
    var steady:=last-(last-prior)*(.62 if grade<2 else .31)
    var arc:float=age*(.69+.07*grade)+i*3.1
    if age>.33:
        var spread:float=minf(1220.,(age-.33)*(270.-grade*47.))
        return steady+Vector3(cos(arc),.14*sin(arc*.6),sin(arc))*spread
    if role==1:return steady+Vector3(sin(arc)*370.,118.,cos(arc)*370.)
    return steady

func consume(key:int)->bool:
    if stage!=Stage.PATROL:return false
    if Stores.radio(key):
        if chaff==0:return false
        chaff-=1
    else:
        if thermal==0:return false
        thermal-=1
    return true

func _choose_home(t,p):
    var shortest:=INF
    for where:Vector3 in t._homes:
        var delta:float=p.node.position.distance_squared_to(where)
        if delta<shortest:
            shortest=delta
            base=where+RESET
    _home_course=1. if p.node.position.z>base.z else -1.
    aim=base+Vector3(0.,515.,_home_course*2840.)
    aim.y=maxf(aim.y,t._floor_at(aim)+290.)
    stage=Stage.HOME
    p.chasing=false
    p.show_since=-1.
    age=INF

func _blocked(t,p)->bool:
    if t.priority and base.length_squared()<1.:return true
    if t._eye.distance_squared_to(base)<1700.*1700. and t._eye.y<125.:return true
    for other in t._pilots:
        if other==p or other.down>=0.:continue
        var route=other.patrol
        if route.base==base and route.stage in [Stage.APPROACH,Stage.TAXI,Stage.WAIT,Stage.ROLL]:return true
    return false

func _pose(p,place:Vector3,direction:Vector3,dt:float):
    if direction.length_squared()>.001:
        p.course=direction.normalized()
        p.yaw=atan2(p.course.x,-p.course.z)
        p.pitch=asin(clampf(p.course.y,-.92,.92))
    p.bank=lerpf(p.bank,0.,minf(1.,dt*3.))
    p.node.transform=Transform3D(Basis.from_euler(Vector3(p.pitch,-p.yaw,-p.bank)),place)

func service(t,p,dt:float)->bool:
    var pos:Vector3=p.node.position
    if stage==Stage.PATROL:
        fuel=maxf(0.,fuel-dt*(.00105+(.00092 if p.chasing else 0.)))
        _refresh-=dt
        if _refresh>0.:return false
        _refresh=.42
        var hp:=int(p.node.get_meta("round_health",100))
        var dry:bool=p.stock.remaining<1 or (p.wing and not p.wing.count and p.stock.remaining<60)
        if hp>32 and fuel>.18 and not dry and not broken:return false
        _choose_home(t,p)
    p.chasing=false
    if stage in [Stage.HOME,Stage.HOLD]:
        if _blocked(t,p):
            if stage!=Stage.HOLD or pos.distance_to(aim)<920.:
                _wave+=1.17
                aim=base+Vector3(cos(_wave)*2890.,730.,sin(_wave)*2890.)
                aim.y=maxf(aim.y,t._floor_at(aim)+370.)
                stage=Stage.HOLD
            return false
        if stage==Stage.HOLD:_choose_home(t,p)
        if Vector2(pos.x-aim.x,pos.z-aim.z).length()>1290.:return false
        stage=Stage.APPROACH
        elapsed=0.
        approach_start=p.node.transform
        _distance=pos.distance_to(base+Vector3(0.,0.,_home_course*740.))
        _transit=maxf(11.,_distance/124.)
    var facing:=Vector3.FORWARD*_home_course
    if stage==Stage.APPROACH and t.priority and base.length_squared()<1. and pos.y>14.:
        aim=base+Vector3(_home_course*2200.,680.,_home_course*1890.)
        stage=Stage.HOLD
        return false
    if stage==Stage.ROLL and t.priority and base.length_squared()<1. and p.speed<34.:stage=Stage.TAXI
    if stage==Stage.APPROACH:
        if _blocked(t,p):
            stage=Stage.HOLD
            aim=base+Vector3(2540.,1060.,-2200.)
            return false
        elapsed+=dt
        var u:=minf(1.,elapsed/_transit)
        var start:=approach_start.origin
        var end:=base-facing*740.
        var point:=start.bezier_interpolate(start-approach_start.basis.z*420.,end-facing*810.+Vector3.UP*72.,end,u)
        var floor_y:float=t._g._ground(point)
        point.y=maxf(point.y,floor_y+maxf(0.,minf(80.,point.distance_to(end)-450.)*.37))
        p.speed=point.distance_to(pos)/maxf(.001,dt)
        _pose(p,point,point-pos,dt)
        if u>=1.:
            stage=Stage.TAXI
            elapsed=0.
        return true
    if stage==Stage.TAXI:
        p.speed=move_toward(minf(p.speed,72.),0.,dt*5.7)
        var park:Vector3=pos+facing*p.speed*dt
        if t.priority and base.length_squared()<1.:park.x=move_toward(park.x,base.x+54.,dt*8.)
        _pose(p,park,facing,dt)
        if p.speed<.01:
            stage=Stage.WAIT
            elapsed=0.
        return true
    if stage==Stage.WAIT:
        if t.priority and base.length_squared()<1.:
            pos.x=move_toward(pos.x,base.x+54.,dt*8.)
            _pose(p,pos,Vector3.RIGHT,dt)
            return true
        if absf(pos.x-base.x)>.05:
            pos.x=move_toward(pos.x,base.x,dt*8.)
            _pose(p,pos,Vector3.LEFT,dt)
            return true
        elapsed+=dt
        if elapsed>=12. and not _blocked(t,p):
            p.stock.refill()
            if p.wing:p.wing.reset()
            p.node.set_meta("round_hp",3)
            p.node.set_meta("round_health",100)
            if t.has_method("restore_airframe"):t.restore_airframe(p)
            reset(p.node)
            stage=Stage.ROLL
        return true
    if stage==Stage.ROLL:
        p.speed=minf(95.,p.speed+dt*11.)
        _pose(p,pos+facing*p.speed*dt,facing,dt)
        if p.speed>88.:stage=Stage.CLIMB
        return true
    if stage==Stage.CLIMB:
        p.speed=minf(175.,p.speed+dt*19.)
        var course:Vector3=(facing+Vector3.UP*.46).normalized()
        var at:Vector3=pos+course*p.speed*dt
        at.y=maxf(at.y,t._g._ground(at)+.02)
        _pose(p,at,course,dt)
        if at.y>=240.:
            stage=Stage.PATROL
            p.deadline=0.
        return true
    return false
