extends RefCounted
## A short, stylised motion hint on the virtual canvas. It never writes to the
## controls, changes shot direction, or changes the result of a contact.
const Rules=preload("res://systems/match_rules.gd")
const INK:=Color("0a1223")
var plane:Node3D
var offset:=Vector2.ZERO
var center:=Vector2.ZERO
var point:=Vector2.ZERO
var active:=false
var _previous:=Vector3.ZERO
var _motion:=Vector2.ZERO

func update(h,dt:float):
    var g=h.game
    active=false
    if not g.get("focus_ring") or g.phase!="flight" or h._watching() or g.player==null or dt<=0.:
        plane=null
        return
    var a:Node3D=g.focus_ring.current
    if g.can_score and (not is_instance_valid(a) or a.position.distance_to(g.player.position)>Rules.PULSE_RANGE):a=g.nearest
    if not is_instance_valid(a) or not a.visible or a.get_meta("round_hp",3)<=0:
        plane=null
        return
    var delta:Vector3=a.position-g.player.position
    if delta.length_squared()>Rules.PULSE_RANGE*Rules.PULSE_RANGE or g.camera.is_position_behind(a.global_position):
        plane=null
        return
    var scale:Vector2=h.size/Vector2(g.surface.size)
    center=g.camera.unproject_position(a.global_position)*scale
    if not h._area.has_point(center):
        plane=null
        return
    if plane!=a:
        plane=a
        _motion=Vector2.ZERO
        offset=Vector2.ZERO
        _previous=delta
    # Compare two frames of relative motion in the same camera pose, so
    # a free-look swipe alone does not fling the cue across the screen.
    var old:Vector3=g.player.global_position+_previous
    if g.camera.is_position_behind(old):_previous=delta
    else:
        var past:Vector2=g.camera.unproject_position(old)*scale
        var slide:=((center-past)/dt).limit_length(600.)
        _motion=_motion.lerp(slide,1.-exp(-dt*13.))
    _previous=delta
    var beat:=smoothstep(0.,Rules.PULSE_RANGE,delta.length())
    var travel:=lerpf(22.,84.,beat)*clampf(1180./Rules.PULSE_SPEED,.55,1.3)
    var wanted:=_motion.limit_length(140.)*(travel/140.)
    offset=offset.lerp(wanted,1.-exp(-dt*16.))
    point=center+offset
    active=h._clear_label(Rect2(point-Vector2.ONE*11.,Vector2.ONE*22.))

func paint(h):
    if not active or not is_instance_valid(plane) or plane.get_meta("round_hp",3)<=0:return
    var gap:=offset.length()
    if gap>24.:
        var n:=int((gap-14.)/8.)
        var step:=offset.normalized()
        for i in n:
            var at:=center+step*(7.+8.*i)
            h.draw_line(at,at+step*4.,Color(h.GOLD,.84),1.6,true)
    h.draw_circle(point,9.,INK,false,3.,true)
    h.draw_circle(point,9.,h.GOLD,false,1.4,true)
    h.draw_circle(point,3.8,INK,true,-1.,true)
    h.draw_circle(point,2.4,h.WHITE,true,-1.,true)
