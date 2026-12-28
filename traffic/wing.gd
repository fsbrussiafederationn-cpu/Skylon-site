extends Node3D
## Training companions. Their slots use a filtered course frame; each
## aircraft integrates its own steering and speed rather than parenting to
## the pilot model. Slots stay clear of the main view and the runway.
const SLOTS:=[
    [Vector3(-39.,5.,38.),Vector3(39.,5.,38.),Vector3(-78.,10.,76.),Vector3(78.,10.,76.)],
    [Vector3(34.,5.,25.),Vector3(68.,10.,50.),Vector3(102.,15.,75.)],
    [Vector3(-44.,5.,42.),Vector3(44.,5.,42.),Vector3(0.,13.,84.)]
]
const NAMES:=["Орион","Астра","Искра","Север"]
const Civil=preload("res://traffic/civil.gd")
const Aircraft=preload("res://planes/aircraft.gd")
var civil
var _g
var members:Array[Node3D]=[]
var _v:Array[Vector3]=[]
var _course:=Quaternion.IDENTITY
var _open:=0.
var _time:=0.
var _started:=false
var _anchor:=Vector3.ZERO
var _preset:=0
var _leader_speed:=0.
var show_team

func setup(g):
    _g=g
    _preset=clampi(g.wing-1,0,2)
    for i in SLOTS[_preset].size():
        var node:=Aircraft.new()
        node.setup(g.kind,true)
        node.name=NAMES[i]
        node.set_meta("callsign",NAMES[i])
        add_child(node)
        members.append(node)
        _v.append(Vector3.ZERO)
        node.hide()
    civil=Civil.new()
    add_child(civil)
    civil.setup(g)
    if g.player.airborne:_join()

func _clearance(pos:Vector3)->float:
    var h:=maxf(0.,_g.ground_map.ground_height(pos.x,pos.z))
    if absf(pos.x)<680. and absf(pos.z)<2050.:h=maxf(85.,h)
    return h+82.

func _join():
    _started=true
    var p=_g.player
    _anchor=p.position
    _course=p.basis.get_rotation_quaternion()
    _leader_speed=p.velocity.length()
    for i in members.size():
        var node:=members[i]
        var offset:Vector3=SLOTS[_preset][i]
        offset.z+=260.+i*35.
        var pos:Vector3=p.position+p.basis*offset
        pos.y=maxf(_clearance(pos)+50.,pos.y)
        node.transform=Transform3D(p.basis,pos)
        _v[i]=p.velocity
        node.show()
        node.reset_physics_interpolation()

func tick(dt:float):
    var p=_g.player
    civil.tick(dt,p.position,p.velocity,_g.weather)
    if not _started:
        if p.airborne and _g.altitude>65.:_join()
        return
    _time+=dt
    var travel:Vector3=p.velocity
    var speed:=travel.length()
    var slow:bool=speed<p.takeoff_speed*.78 or p.stalled or not p.airborne
    var expand:=1. if slow or _g.altitude<145. else .66 if _g.weather in [4,6,7,8] else 0.
    _open=move_toward(_open,expand,dt*.63)
    var lead:Quaternion=p.basis.get_rotation_quaternion()
    _course=_course.slerp(lead,1.-exp(-dt*5.2)).normalized()
    _anchor=p.position
    _leader_speed=lerpf(_leader_speed,speed,1.-exp(-dt*1.6))
    var frame:=Basis(_course)
    if show_team:
        show_team.tick(dt,frame)
        frame=show_team.course
        travel=show_team.travel
        _anchor=show_team.origin
    var arrival_speed:=70. if _g.kind!=2 else 45.
    for i in members.size():
        var node:=members[i]
        var offset:Vector3=SLOTS[_preset][i]
        if show_team:offset=show_team.slot(i)
        offset*=.82 if _g.kind==2 else 1.
        offset*=1.+_open*.58
        offset.y+=2.8*sin(_time*.86+i*2.35)
        offset.z+=3.8*sin(_time*.47+i*.62)
        var goal:=_anchor+frame*offset
        if show_team and show_team._pitch_time>=0.:travel=show_team.travel+frame.x.cross(frame*offset)*(TAU/14.)
        if slow:
            # Give a stopped/landed leader space by circling, one slot at a time.
            var phase:=_time*arrival_speed/490.+TAU*i/members.size()
            goal=_anchor+Vector3(sin(phase)*490.,215.+i*40.,cos(phase)*490.)
            travel=Vector3(cos(phase)*arrival_speed,0.,-sin(phase)*arrival_speed)
        var pos:=node.position
        var miss:=goal-pos
        var min_y:=_clearance(goal)
        if goal.y<min_y:
            # Retain vertical separation when all slots sit below the ridge.
            goal.y=min_y+float(i)*16.
            miss.y=goal.y-pos.y
        var requested:=travel+miss.limit_length(105.)*1.25
        requested=requested.limit_length(maxf(115.,_leader_speed+arrival_speed))
        var diff:Vector3=pos-p.position
        var side:=frame.x*(1. if offset.x>=0 else -1.)
        if diff.length_squared()<1600.:
            requested+=diff.normalized()*maxf(0.,(39.-diff.length())*1.6)
            if diff.length_squared()<30.*30.:requested+=side*19.
        for j in members.size():
            if j==i:continue
            var between:=pos-members[j].position
            if between.length_squared()<1050.:
                requested+=between.normalized()*(33.-between.length())*2.
        var anticip:=_clearance(pos+requested*1.75)
        if pos.y+requested.y*1.75<anticip:requested.y=(anticip-pos.y)/1.75
        _v[i]=_v[i].lerp(requested,1.-exp(-dt*4.8))
        pos+=_v[i]*dt
        if show_team:
            for j in range(-1,i):
                var other:Vector3=p.position if j<0 else members[j].position
                var away:=pos-other
                if away.length_squared()<21.*21.:
                    pos=other+away.normalized()*21. if away.length()>.005 else other+side*21.
        pos.y=maxf(pos.y,_clearance(pos))
        pos.x=clampf(pos.x,-29990.,29990.)
        pos.z=clampf(pos.z,-29990.,29990.)
        # Keep formation through inverted flight without rebuilding roll
        # from a world-up heading near the vertical.
        var facing:=_v[i].normalized()
        var target_basis:=frame
        if facing.length_squared()>.8 and absf(facing.dot(frame.y))<.97:
            target_basis=Basis.looking_at(facing,frame.y)
            var lean:=clampf(miss.dot(frame.x)*.002,-.31,.31)
            target_basis=target_basis*Basis(Vector3.FORWARD,lean)
        node.transform=Transform3D(node.basis.slerp(target_basis,1.-exp(-dt*6.2)).orthonormalized(),pos)
