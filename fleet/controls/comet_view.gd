extends Node3D
## Screen choreography for the arcade round. Each sparkle is an animated
## score token. Only the game runs the round and awards points.
const Art=preload("res://flight/comet.gd")
const Rules=preload("res://systems/match_rules.gd")
const CAPACITY:=Rules.CLIP_SALVO_COUNT
const INTERVAL:=Rules.CLIP_SALVO_GAP
const DURATION:=Rules.CLIP_MAX_AGE
class Slot extends Node3D:
    var clip=preload("res://flight/score_clip.gd").new()
    var actor:Node3D
    var index:=-1
var _batch:=MultiMesh.new()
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

func setup(rotor:bool):
    # All repeat artwork shares a single draw. The light transforms double
    # as handles for the spectator camera, including the oldest live repeat.
    var capacity:=ceili(DURATION/(INTERVAL if rotor else Rules.TAG_DELAY))+2
    var instances:=MultiMeshInstance3D.new()
    _batch.transform_format=MultiMesh.TRANSFORM_3D
    _batch.mesh=Art.ART
    _batch.instance_count=capacity
    _batch.visible_instance_count=0
    instances.multimesh=_batch
    instances.material_override=Art.paint
    instances.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instances.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    add_child(instances)
    for i in capacity:
        var anchor:=Slot.new()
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
        cancel()
    elif is_instance_valid(_newest) and _newest.visible:
        _watched=_newest
        live=true
        _cut=true
    else:
        armed=true

func cancel():
    _keyboard=false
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

func add_token(g,active_art:Node3D=null):
    if delay>.0001 or remaining<=0 or g.phase!="flight":return
    remaining-=1
    delay=INTERVAL
    g.sound.cue("launch")
    if is_instance_valid(active_art):
        track(active_art)
        return
    var item:=_take()
    var side:=1. if remaining%2 else -1.
    if g.focus_ring.ready:
        item.actor=g.focus_ring.current
        item.index=g.focus_ring.index
    item.clip.begin(g.player,item.actor,Vector3(side*3.1,2.,-.3))
    item.transform=Transform3D(g.player.basis.scaled(Vector3.ONE*.6),item.clip.point)
    item.reset_physics_interpolation()
    track(item)

func advance(dt:float,focus=null):
    delay=maxf(0.,delay-dt)
    var visible_count:=0
    for slot in _slots:
        if not slot.visible:continue
        if slot.actor and (not focus or not focus.in_view[slot.index] or focus.flash>0. and focus.reply_actor==slot.actor):
            slot.actor=null
        slot.clip.advance(dt,slot.actor)
        if not slot.clip.active:
            slot.hide()
            continue
        var f:Vector3=slot.clip.facing
        var up:=Vector3.RIGHT if absf(f.y)>.99 else Vector3.UP
        slot.transform=Transform3D(Basis.looking_at(f,up).scaled(Vector3.ONE*.6),slot.clip.point)
        _batch.set_instance_transform(visible_count,slot.transform)
        visible_count+=1
    if _batch.visible_instance_count!=visible_count:_batch.visible_instance_count=visible_count

# Pin the selected piece until it disappears. Later button repeats must
# never yank the viewer from one animation to another.
func camera_tick(g):
    if live and (not is_instance_valid(_watched) or not _watched.visible):cancel()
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
