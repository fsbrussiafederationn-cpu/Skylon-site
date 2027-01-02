extends Node3D
## Screen choreography for the arcade round. Each sparkle is an animated
## score token. Only the game runs the round and awards points.
const Art=preload("res://flight/comet.gd")
const Rules=preload("res://systems/match_rules.gd")
const Stores=preload("res://systems/air_stores.gd")
const CAPACITY:=Rules.CLIP_SALVO_COUNT
const INTERVAL:=Rules.CLIP_SALVO_GAP
const DURATION:=Rules.CLIP_MAX_AGE
class Slot extends Node3D:
    var clip=preload("res://flight/score_clip.gd").new()
    var actor:Node3D
    var index:=-1
    var phase:=0
var burning:=false
var plumes
var _nearby:Array[Node3D]=[]
var _active_count:=0
var _batch:MultiMesh
var _artwork=preload("res://flight/store_batch.gd").new()
var remaining:=CAPACITY
var delay:=0.
var _slots:Array[Slot]=[]
var _next:=0
var _newest:Node3D
var _watched:Node3D
var _cut:=false
var _keyboard:=false
var armed:=false
var live:=false
var _saved_fov:=0.
var _saved_near:=0.

func setup(rotor:bool,key:=0,other:=0):
    # One draw per selected family. The light transforms double
    # as handles for the spectator camera, including the oldest live repeat.
    _nearby.resize(preload("res://flight/traffic.gd").COUNT)
    var capacity:=ceili(DURATION/(INTERVAL if rotor else Rules.TAG_DELAY))+2
    _artwork.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    _artwork.init_pool(capacity)
    _artwork.pair(key,other)
    _batch=_artwork.multimesh
    add_child(_artwork)
    for i in capacity:
        var anchor:=Slot.new()
        anchor.phase=i%6
        anchor.hide()
        add_child(anchor)
        _slots.append(anchor)

func _take()->Slot:
    var slot:=_slots[_next]
    _next=(_next+1)%_slots.size()
    slot.show()
    slot.index=-1
    slot.actor=null
    return slot

func keep_tail(sparks):
    if not sparks.token.visible or not sparks.clip.active:return
    var slot:=_take()
    var spare=slot.clip
    slot.clip=sparks.clip
    sparks.clip=spare
    slot.transform=sparks.token.transform
    if _watched==sparks.token:_watched=slot
    if _newest==sparks.token:_newest=slot

func letterbox()->bool:
    return armed or live

func toggle():
    if armed or live:
        _close_view()
    elif is_instance_valid(_newest) and _newest.visible:
        _watched=_newest
        live=true
        _cut=true
    else:
        armed=true

func cancel():
    _keyboard=false
    _close_view()

func _close_view():
    armed=false
    live=false
    _watched=null

func track(art:Node3D):
    _newest=art
    if armed:
        _watched=art
        armed=false
        live=true
        _cut=true

func rail()->Vector3:
    return Vector3(-3.1 if remaining%2 else 3.1,2.,-.3)

func add_token(g,active_art:Node3D=null):
    if delay>.0001 or remaining<=0 or g.phase!="flight":return
    var offset:=rail()
    remaining-=1
    delay=INTERVAL
    g.sound.cue("launch")
    if is_instance_valid(active_art):
        track(active_art)
        return
    var item:=_take()
    var key:int=g.sortie.live.round_id()
    if g.focus_ring.ready and Stores.mode(key)==Stores.IR:
        item.actor=g.focus_ring.current
        item.index=g.focus_ring.index
    item.clip.begin(g.player,item.actor,offset,key)
    item.transform=Transform3D(g.player.basis.scaled(Vector3.ONE*.6),item.clip.point)
    item.reset_physics_interpolation()
    track(item)

func _contacts(g):
    _active_count=0
    for a in g.traffic.bots:
        if not a.visible or a.get_meta("team",1)==0 or a.get_meta("round_hp",0)<=0:continue
        _nearby[_active_count]=a
        _active_count+=1

# Small swept arcade hit zones, tested only for manual, beam and non-seeking
# shots. A missed guided clip may never switch to a different aircraft.
func touch_actor(g,before:Vector3,after:Vector3,window:float)->bool:
    var center:=(before+after)*.5
    var radius:=window+before.distance_to(after)*.5
    for i in _active_count:
        var actor:=_nearby[i]
        if actor.position.distance_squared_to(center)>radius*radius:continue
        if actor.get_meta("round_hp",0)<=0:continue
        var near:=Geometry3D.get_closest_point_to_segment(actor.position,before,after)
        if near.distance_squared_to(actor.position)>window*window:continue
        if not g.clear_view(before,actor.position+actor.basis.y*1.8):continue
        g.bot_out(actor)
        return true
    return false

func draw_fire(engine,eye:Basis):
    for slot in _slots:
        if slot.visible and slot.clip.age<2.6:
            var back:Vector3=-slot.clip.facing
            engine._flame(slot.clip.point+back*1.19,back,.58,slot.clip.age*1.45,eye)

func advance(dt:float,focus=null,g=null):
    delay=maxf(0.,delay-dt)
    burning=false
    var visible_count:=0
    var secondary:=0
    var cached:=false
    if g and g.sparks.clip.active and g.sparks.clip.round_id in [2101,2201]:
        _contacts(g)
        cached=true
    for slot in _slots:
        if not slot.visible:continue
        var clip=slot.clip
        slot.phase=(slot.phase+1)%6
        if slot.actor:
            if not focus or not slot.actor.visible or slot.actor.get_meta("round_hp",0)<=0 or slot.actor.get_meta("life",0)!=clip.life:
                slot.actor=null
            elif (focus.flash>0. and focus.reply_actor==slot.actor) or (g and (slot.phase==0 or slot.actor.position.distance_squared_to(clip.point)<4096.) and focus._obscured(g,slot.actor,clip)):
                slot.actor=null
        var before:Vector3=clip.point
        clip.advance(dt,slot.actor)
        if g and g.get("sector") and not slot.actor and clip.active and g.sector.trace(before,clip.point,true):clip.active=false
        if g and slot.phase==0 and clip.active and clip.point.y<=g._ground(clip.point):clip.active=false
        if g and clip.complete and slot.actor:g.bot_out(slot.actor)
        if g and clip.active and Stores.mode(clip.round_id)==Stores.SALVO:
            if not cached:
                _contacts(g)
                cached=true
            if touch_actor(g,before,clip.point,13.):clip.active=false
        if not clip.active:
            slot.hide()
            continue
        var f:Vector3=clip.facing
        var up:=Vector3.RIGHT if absf(f.y)>.99 else Vector3.UP
        slot.transform=Transform3D(Basis.looking_at(f,up).scaled(Vector3.ONE*.6),clip.point)
        if clip.age<2.6:
            burning=true
            if plumes:plumes.trace(clip.tail,clip.point-f*1.19,clip.smoke*(1.-smoothstep(1.25,2.6,clip.age)),true)
        if _artwork.alternate and clip.round_id==_artwork.alternate:
            _artwork.extra.multimesh.set_instance_transform(secondary,slot.transform)
            secondary+=1
        else:
            _batch.set_instance_transform(visible_count,slot.transform)
            visible_count+=1
    _artwork.counts(visible_count,secondary)

# Pin the selected piece until it disappears. Later button repeats must
# never yank the viewer from one animation to another.
func camera_tick(g):
    if live and (not is_instance_valid(_watched) or not _watched.visible):_close_view()
    if not live:
        if _saved_fov>0.:
            g.camera.near=_saved_near
            g.camera.fov=_saved_fov
            g.cabin.active(g.distance_mode==2)
            _saved_fov=0.
            g.camera.reset_physics_interpolation()
        return
    if _saved_fov==0.:
        _saved_fov=g.camera.fov
        _saved_near=g.camera.near
        g.cabin.active(false)
    var c:Camera3D=g.camera
    var b:=_watched.global_basis.orthonormalized()
    var center:=_watched.global_position
    var zoom:=clampf(_watched.scale.x,.6,15.)
    c.fov=52.
    c.near=.12
    c.position=center+b*Vector3(4.4,1.35,3.8)*zoom
    c.position.y=maxf(c.position.y,g._ground(c.position)+1.2)
    if c.position.distance_squared_to(center)>.01:
        var dir:Vector3=c.position-center
        c.look_at(center,Vector3.UP if absf(dir.normalized().y)<.998 else Vector3.RIGHT)
    if _cut:
        c.reset_physics_interpolation()
        _cut=false
