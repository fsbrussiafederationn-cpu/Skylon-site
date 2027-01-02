extends RefCounted
## Solo match pressure. Bursts are visual cues for a dice roll, never an
## intercept solver. Only one tap in a short series can remove a pip.
const Rules=preload("res://systems/match_rules.gd")
const Stock=preload("res://systems/stock.gd")
const CUE_TIME:=.31
const LIMIT:=10
const FOLLOWERS:=2
class Cue:
    var from:=Vector3.ZERO
    var to:=Vector3.ZERO
    var offset:=Vector3.ZERO
    var active:=false
    var owner:Node3D
    var hit:=false
    var age:=0.
var _g
var grade:=1
var _refresh:=0.
var _ticks:=0
var _random:=RandomNumberGenerator.new()
var _protected:=0.
var _cues:Array[Cue]=[]
var _following:=PackedInt32Array([-1,-1])
var busy:=false
var lost_pips:=0
var impact_left:=0.
var side:=Vector2.ZERO
var _kick:=0.
var _rattle:AudioStreamPlayer

func setup(g):
    _g=g
    grade=clampi(int(g.service.get("rival_grade",1)),0,Rules.GRADES.size()-1)
    _random.randomize()
    for i in LIMIT:_cues.append(Cue.new())
    _rattle=AudioStreamPlayer.new()
    _rattle.stream=g.pulses._players[0].stream
    _rattle.bus=g.pulses._players[0].bus
    _rattle.pitch_scale=.83
    _rattle.volume_linear=.20
    g.pulses.add_child(_rattle)

func _assign():
    var crew=_g.traffic._pilots
    _ticks+=1
    for p in crew:
        p.chasing=false
        p.patrol.think(_g,p,grade,.20,_random)
    for j in FOLLOWERS:
        var prior:=_following[j]
        _following[j]=-1
        if _g.clock<6. or (j>0 and grade==0):continue
        var distance:=9700.
        for i in crew.size():
            var p=crew[i]
            var info=p.patrol
            if p.down>=0. or info.stage or p.chasing or p.node.get_meta("team",1)==0 or not p.node.visible or p.stock.remaining<=0:continue
            if j>0 and _following[0]>=0:info.receive(p,crew[_following[0]],_following[0])
            if info.age>info.SEARCH[grade]:continue
            var d:float=p.node.position.distance_to(info.last)-(550. if i==prior else 0.)+info.age*290.
            if info.shared:d-=630.
            if d>=distance:continue
            distance=d
            _following[j]=i
        if _following[j]<0:continue
        var chosen=crew[_following[j]]
        chosen.chasing=true
        chosen.patrol.role=j
        chosen.trail_point=chosen.patrol.search(grade,_following[j])
    for p in crew:
        if not p.chasing:p.series=0

func can_reply(actor:Node3D)->bool:
    var i:=int(actor.get_meta("air_index",-1))
    if i<0:return false
    var p=_g.traffic._pilots[i]
    return p.down<0. and not p.patrol.stage and p.patrol.seen and not p.patrol.broken

func _eligible(p)->bool:
    if p.patrol.stage or (not p.patrol.seen and p.patrol.age>.45):return false
    if p.down>=0. or not p.node.visible or p.node.get_meta("team",1)==0:return false
    var rel:Vector3=p.node.to_local(_g.player.position)
    if rel.length_squared()>Rules.RIVAL_RADIUS*Rules.RIVAL_RADIUS or rel.z>=0.:return false
    if absf(rel.x)>-rel.z*.34 or absf(rel.y)>-rel.z*.34:return false
    return _g._seen_by(p.node,_g.player)

func _play(p):
    if p.break_left>0. or p.stock.locked or p.stock.remaining==0:return
    var start:bool=p.series==0
    if not _eligible(p):
        p.series=0
        p.break_left=.14
        return
    if not p.stock.take():return
    if start:p.series=Rules.RIVAL_TAPS[grade]
    p.series-=1
    p.break_left=Stock.GAP if p.series>0 else Rules.RIVAL_BREAK[grade]+_random.randf()*.72
    _rattle.play()
    for c in _cues:
        if c.active:continue
        c.active=true
        c.age=0.
        c.owner=p.node
        c.from=p.node.position+p.node.basis.y*1.9
        # Dice only. A short animation follows the avatar during that roll.
        c.hit=start and _protected<=0. and _random.randf()<Rules.RIVAL_CHANCE[grade]+p.skill*.18
        var spread:float=(3.4-grade)*_random.randf_range(3.,7.)
        var radius:float=preload("res://fleet/catalog.gd").SPAN[_g.vehicle_id()]*.487
        c.offset=Vector3(_random.randf_range(-radius,radius),.6,_random.randf_range(-2.,3.)) if c.hit else Vector3(cos(p.series*4.),sin(p.series*4.),0.)*spread
        c.to=_g.player.position+_g.player.basis*(Vector3.UP*1.85+c.offset)
        busy=true
        break

func hit(source:Node3D,full:=false,point:=Vector3.INF,origin:=Vector3.INF):
    if _g.phase!="flight" or not _g.player.airborne or _g.paused:return
    var v:Vector3=_g.player.to_local(source.position) if is_instance_valid(source) else Vector3.BACK
    if origin.is_finite():v=_g.player.to_local(origin)
    side=Vector2(v.x,v.z).normalized()
    if side==Vector2.ZERO:side=Vector2.DOWN
    _protected=1.1
    _kick=.19
    impact_left=.9
    lost_pips+=Rules.PIPS if full else 1
    if lost_pips>=Rules.PIPS:
        _g.lives-=1
        lost_pips-=Rules.PIPS
        _g.condition.impact(v.x,_g.lives)
    else:
        _g.condition.mark(1 if v.x<0. else 2,7.,"Попадание")
    if point.is_finite() and not full:
        var flash:Vector3=_g.air_effects.marks.contact(_g.player,point,_g.lives<=1 or lost_pips==0)
        _g.pulses.spark(flash,false,_g.player)
        point=flash
    if _g.get("sortie") and _g.sortie.live:_g.sortie.live.health.impact(v,full,full or lost_pips==0,point)
    _g.sound.cue("hit",1. if full else .67)
    if _g.lives<=0:_g._finish("Очки прочности закончились",false,source)

func tick(dt:float):
    _protected=maxf(0.,_protected-dt)
    _kick=maxf(0.,_kick-dt)
    impact_left=maxf(0.,impact_left-dt)
    if not _g.player.airborne or _g.phase!="flight":
        if _ticks>0:
            for p in _g.traffic._pilots:
                p.chasing=false
                p.series=0
            _ticks=0
            _following.fill(-1)
            _refresh=0.
        for c in _cues:c.active=false
        busy=false
        return
    _refresh-=dt
    if _refresh<=0.:
        _refresh=.20
        _assign()
    for p in _g.traffic._pilots:
        if p.break_left>0.:p.break_left=maxf(0.,p.break_left-dt)
        if p.chasing and _g.warning<=0. and p.break_left<=.00001:
            p.break_left=0.
            _play(p)
    busy=false
    for c in _cues:
        if not c.active:continue
        c.age+=dt
        if c.owner.get_meta("round_hp",3)<=0:
            c.active=false
            continue
        if c.age<CUE_TIME:
            busy=true
            c.to=_g.player.position+_g.player.basis*(Vector3.UP*1.85+c.offset)
            continue
        c.active=false
        if c.hit and _protected<=0. and _g.warning<=0. and _g._seen_by(c.owner,_g.player):
            hit(c.owner,false,c.to)
            if _g.phase=="end":return

func draw(ink,eye:Basis):
    for c in _cues:
        if not c.active:continue
        var f:=minf(1.,c.age/CUE_TIME)
        var a:=c.from.lerp(c.to,maxf(0.,f-.1))
        var b:=c.from.lerp(c.to,f)
        var w:=maxf(.045,_g.camera.position.distance_to(b)*.0019)
        ink._stroke(a,b,eye.x*w*1.6,Color("ff643e94"))
        ink._stroke(a,b,eye.y*w,Color("ffe3a2"))

func shake():
    if _kick<=0. or _g.comet_view.live:return
    if _g.up.has("mobile") and _g.up.mobile.prefs.get("reduced",false):return
    var kick:=.006*_kick/.19
    _g.camera.rotate_object_local(Vector3.RIGHT,kick*sin(121.*_kick))
    _g.camera.rotate_object_local(Vector3.BACK,kick*cos(93.*_kick))

func indicator(h):
    if impact_left<=0. or _g.comet_view.live:return
    var at:Vector2=h.size*.5
    var a:=side.angle()
    var tone:=Color(1.,.32,.19,clampf(impact_left*2.,0.,1.))
    h.draw_arc(at,111.,a-.26,a+.26,12,Color(.15,.06,.04,tone.a*.8),7.,true)
    h.draw_arc(at,111.,a-.26,a+.26,12,tone,4.,true)
    h.draw_line(at+side*97.,at+side*106.,tone,3.,true)
