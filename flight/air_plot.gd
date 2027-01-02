extends RefCounted
## A small course-up inset for this round. Uses the same scene positions and
## team palette as the labels. No extra world, texture, sensors or camera.
const Cards=preload("res://flight/contact_labels.gd")
const SPAN:=6000.
const MAX_AIR:=24
const MAX_CLIPS:=60
const WARM:=Color("ffdc6b")
const DIAL=preload("res://flight/instruments/dial.svg")
const JET=preload("res://flight/instruments/silhouette.svg")
const STREAK=preload("res://flight/instruments/streak.svg")
const FRONT:=Color("d4f1ff")
const TRAIL:=Color("83cce8")
const ART_SCALE:=.959
var center:=Vector2.ZERO
var scale:=0.
var _origin:=Vector2.ZERO
var _turn:=0.
var _at:=PackedVector2Array()
var _paper:=PackedColorArray()
var _span:=SPAN
var aircraft:=0
var tokens:=0
var _direction:=PackedFloat32Array()
var _sweep:=ArrayMesh.new()

# Static quads for an arbitrary number of identical glyphs. The same
# three draw calls cover a single aircraft and a busy rotorcraft round.
var _planes:=MultiMesh.new()
var _clips:=MultiMesh.new()
var _lights:=MultiMesh.new()

func _quad(batch:MultiMesh,count:int,box:Rect2):
    var corners:=PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)])
    var data:=[]
    data.resize(Mesh.ARRAY_MAX)
    data[Mesh.ARRAY_VERTEX]=corners
    data[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
    data[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,2,3,0])
    var shape:=ArrayMesh.new()
    shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
    batch.transform_format=MultiMesh.TRANSFORM_2D
    batch.use_colors=batch!=_lights
    batch.mesh=shape
    batch.instance_count=count
    batch.visible_instance_count=0

func _init():
    _quad(_planes,MAX_AIR,Rect2(-8,-8,16,16))
    _quad(_clips,MAX_CLIPS,Rect2(-5,-4,10,16))
    _quad(_lights,MAX_CLIPS,Rect2(-1.6,-3.6,3.2,3.2))
    _at.resize(MAX_AIR+MAX_CLIPS)
    _paper.resize(_at.size())
    _direction.resize(_at.size())
    # One translucent fan, baked once. Only its 2D transform changes.
    var pos:=PackedVector2Array()
    var colors:=PackedColorArray()
    for i in 28:
        var w:=float(i)/28.
        var v:=float(i+1)/28.
        pos.append(Vector2.ZERO)
        pos.append(Vector2.RIGHT.rotated(-1.51*w))
        pos.append(Vector2.RIGHT.rotated(-1.51*v))
        colors.append(Color(FRONT,.018))
        colors.append(Color(TRAIL,.16*pow(1.-w,2.1)))
        colors.append(Color(TRAIL,.16*pow(1.-v,2.1)))
    var data:=[]
    data.resize(Mesh.ARRAY_MAX)
    data[Mesh.ARRAY_VERTEX]=pos
    data[Mesh.ARRAY_COLOR]=colors
    _sweep.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)

func _sample(actor:Node3D,tint:Color,plane:bool,contact=null):
    var at:Vector3=contact.at if contact else actor.position
    var flat:=Vector2(at.x,at.z)-_origin
    var d:=flat.length()
    if _span<=0. or d>_span:return
    var index:=aircraft+tokens
    # Open up the very small distances around the centre of a phone screen.
    var local:=flat.rotated(_turn)
    var unit:=local.normalized() if d>.001 else Vector2.UP
    var radius:=lerpf(18. if plane else 5.,scale-8.,sqrt(d/_span))
    _at[index]=center+unit*radius
    _direction[index]=(contact.course if contact else atan2(-actor.basis.z.x,actor.basis.z.z))+_turn
    _paper[index]=tint
    if plane:aircraft+=1
    else:tokens+=1

func capture(g,box:Rect2):
    center=box.get_center()
    scale=box.size.x*.5*ART_SCALE
    _turn=-g.player.heading
    _origin=Vector2(g.player.position.x,g.player.position.z)
    aircraft=0
    tokens=0
    var ops=g.sortie.live if g.get("sortie") else null
    _span=ops.radar_range() if ops else SPAN
    if is_instance_valid(g.traffic):
        for other in g.traffic.bots:
            if aircraft>=MAX_AIR:break
            if ops and (not ops.sensors.equipment() or not ops.health.radar_on()):continue
            if not other.visible or other.get_meta("round_hp",3)<=0:continue
            var echo=ops.sensors.read(other) if ops else null
            if ops and (ops.sensors.sampled or ops.cfg.realism>0):
                if not echo:continue
                if ops.cfg.radar==2 and ops.tracking!=other:continue
                if not echo.stale and not echo.return_seen and not (ops.cfg.realism==0 and echo.optical):continue
            elif ops and not ops.radar_show(other):continue
            var tint:Color=Cards.ENEMY if other.get_meta("team",1)==1 else Cards.FRIEND
            if echo and echo.stale:tint=Color(FRONT,clampf(1.-echo.age/5.6,.14,.76))
            _sample(other,tint,true,echo)
    if is_instance_valid(g.sparks):
        if g.sparks.token.visible:_sample(g.sparks.token,WARM,false)
        if g.sparks.response.visible and (not ops or ops._warned):_sample(g.sparks.response,Color("ff9f4f"),false)
    if g.comet_view:
        for slot in g.comet_view._slots:
            if tokens>=MAX_CLIPS:break
            if slot.visible:_sample(slot,WARM,false)

func paint(h,box:Rect2):
    capture(h.game,box)
    var c:=center
    var r:=scale
    h.draw_texture_rect(DIAL,box,false)
    var a:float=fposmod(h.game.clock*1.17,TAU)-.63
    var ops=h.game.sortie.live if h.game.get("sortie") else null
    if not h._option6("reduced",false) and (not ops or (ops.sensors.equipment() and ops.health.radar_on())):
        h.draw_mesh(_sweep,null,Transform2D(a,Vector2.ONE*r,0.,c))
        var edge:=c+Vector2.RIGHT.rotated(a)*r
        h.draw_line(c,edge,Color(FRONT,.29),1.2,true)
    var u:=box.size.x/120.
    var up:=c-Vector2(0,55.*u)
    h.draw_colored_polygon(PackedVector2Array([up-Vector2(0,6.*u),up+Vector2(5.,5.)*u,up+Vector2(-5.,5.)*u]),h.GOLD)
    var game=h.game
    var field=game.get("arena")
    if game.get("sector") and game.sector.ground_mode:field=game.sector
    var direction:=Vector2.ZERO
    if ops and ops.rescue:
        direction=Vector2(ops.rescue.target.x,ops.rescue.target.z)-_origin
    elif field and field.nearest>=0:
        var target:Vector3=field.HOME if field.homeward else field.centers[field.nearest]
        direction=Vector2(target.x,target.z)-_origin
    elif game.get("nav") and game.nav.active(game):
        direction=game.nav_points[game.nav.cursor]-game.nav.location(game)
    elif h._on(h.RUNWAY) and not h._on_strip(game.player.position):
        direction=-_origin
    if not direction.is_zero_approx():
        var pos:=c+direction.normalized().rotated(_turn)*r*.77
        var v:=Vector2(0,4.7*u)
        var w:=Vector2(4.7*u,0)
        h.draw_polyline(PackedVector2Array([pos+v,pos+w,pos-v,pos-w,pos+v]),h.GOLD,1.35*u,true)
    _update_batches()
    if aircraft:h.draw_multimesh(_planes,JET)
    if tokens:
        h.draw_multimesh(_clips,STREAK)
        h.draw_multimesh(_lights,null)
    h._glyph(h.JET,c,23.*u)

func _update_batches():
    for i in aircraft:
        _planes.set_instance_transform_2d(i,Transform2D(_direction[i],_at[i]))
        _planes.set_instance_color(i,_paper[i])
    for j in tokens:
        var i:=aircraft+j
        var tr:=Transform2D(_direction[i],_at[i])
        _clips.set_instance_transform_2d(j,tr)
        _clips.set_instance_color(j,_paper[i])
        _lights.set_instance_transform_2d(j,tr)
    _planes.visible_instance_count=aircraft
    _clips.visible_instance_count=tokens
    _lights.visible_instance_count=tokens
