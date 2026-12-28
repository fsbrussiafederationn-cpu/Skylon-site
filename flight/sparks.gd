extends MeshInstance3D
## Short decorative trails and stars for the arcade scoring animation.
var reply_actor:Node3D
var reply_flash:=0.
const Cinders=preload("res://flight/cinders.gd")
var embers=Cinders.new()
var distant_embers=Cinders.new()
var reduced:=false
var _prior_flash:=0.
var sweep := 0.
var glint := 0.
var other:Node3D
var end := Vector3.ZERO
var painter := ImmediateMesh.new()
var paint := ShaderMaterial.new()
const Comet=preload("res://flight/comet.gd")
var token=Comet.new()
var response=Comet.new()
var opponent:Node3D
var incoming:=0.
const Rules=preload("res://systems/match_rules.gd")
var clip=preload("res://flight/score_clip.gd").new()
var trail:=PackedVector3Array()
var _head:=0
var _length:=0
var lost:=false
var _pending:=false
var _offset:=Vector3.ZERO
var _art_origin:=Basis.IDENTITY
var _reply_start:=Transform3D.IDENTITY
var _attached_reply:=false
const Wing=preload("res://flight/wing_display.gd")
var pass_time := 0.
var pass_pos := Vector3.ZERO
var pass_dir := Vector3.FORWARD

func start_effect(actor:Node3D,player:Node3D=null,offset:=Vector3.ZERO):
    _offset=offset
    other=actor
    lost=actor==null
    _length=0
    _head=0
    token.visible=false
    sweep=Rules.CLIP_MAX_AGE
    _pending=true
    if player:_begin(player)

func _begin(player):
    _pending=false
    var attached:=_offset!=Vector3.ZERO
    clip.begin(player,other,_offset if attached else Vector3(4.4,1.4,1.))
    _art_origin=player.basis.orthonormalized()
    if attached:
        token.visible=true
        token.transform=Transform3D(_art_origin.scaled(Vector3.ONE*Wing.SCALE),clip.point)
    else:token.show_at(clip.point,clip.facing,1.)
    token.reset_physics_interpolation()

func miss():
    lost=true
    other=null

func begin_reply(actor:Node3D,offset:Vector3):
    opponent=actor
    _attached_reply=true
    _reply_start=actor.transform*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*Wing.SCALE),offset)
    response.transform=_reply_start
    response.show()
    response.reset_physics_interpolation()

func break_reply():
    _attached_reply=false
    if response.visible:
        pass_time=.54
        pass_pos=response.position
        pass_dir=(-response.basis.z+response.basis.x*.55).normalized()
    opponent=null
    incoming=0.

func _ready():
    add_child(token)
    trail.resize(Rules.CLIP_TRAIL)
    add_child(response)
    mesh=painter
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    paint.shader=preload("res://flight/ember.gdshader")

func line(a:Vector3,b:Vector3,right:Vector3,color:Color,kind:=0.):
    painter.surface_set_color(color)
    painter.surface_set_uv(Vector2(kind,0))
    painter.surface_add_vertex(a-right)
    painter.surface_set_uv(Vector2(kind,1))
    painter.surface_add_vertex(a+right)
    painter.surface_set_uv(Vector2(kind+1.,1))
    painter.surface_add_vertex(b+right)
    painter.surface_add_vertex(b+right)
    painter.surface_set_uv(Vector2(kind+1.,0))
    painter.surface_add_vertex(b-right)
    painter.surface_set_uv(Vector2(kind,0))
    painter.surface_add_vertex(a-right)

func star(a:Vector3,rad:float,c:Color,eye:Basis):
    var x:=eye.x*rad*1.63
    line(a-x,a+x,eye.y*rad*1.63,c,2.)

func tick(dt:float,player:Node3D,eye:Basis):
    if painter.get_surface_count(): painter.clear_surfaces()
    if _pending and sweep>0.:_begin(player)
    token.visible=false
    response.visible=false
    if reply_flash>_prior_flash and is_instance_valid(reply_actor):distant_embers.open(reply_actor,false)
    _prior_flash=reply_flash
    if embers.age>=Cinders.LIFE and distant_embers.age>=Cinders.LIFE and sweep<=0 and glint<=0 and incoming<=0 and pass_time<=0:return
    painter.surface_begin(Mesh.PRIMITIVE_TRIANGLES,paint)
    if sweep>0.:
        clip.advance(dt,other)
        var path:Vector3=clip.point
        var d:=maxf(1.,player.position.distance_to(path)*.005)
        if _offset!=Vector3.ZERO:
            var blend:=smoothstep(0.,.42,clip.age)
            # Tiny separation beat so even a fast chase camera sees the
            # hand-off from the instanced prop to the individual clip.
            path-=_art_origin.y*.92*blend*(1.-smoothstep(.42,1.35,clip.age))
            d=lerpf(Wing.SCALE,d,blend)
            token.show_at(path,clip.facing,d)
            if blend<1.:token.basis=_art_origin.slerp(token.basis.orthonormalized(),blend).scaled(Vector3.ONE*d)
        else:token.show_at(path,clip.facing,d)
        var tip:Vector3=path+token.basis.z*1.56
        star(tip,.43*d,Color(1,.79,.43,.95),eye)
        trail[_head]=tip
        _head=(_head+1)%Rules.CLIP_TRAIL
        _length=mini(_length+1,Rules.CLIP_TRAIL)
        var j:=posmod(_head-_length,Rules.CLIP_TRAIL)
        for k in range(1,_length):
            var a:=trail[j]
            j=(j+1)%Rules.CLIP_TRAIL
            var b:=trail[j]
            var bright:=float(k)/_length
            var thick:=maxf(.062,player.position.distance_to(b)*.0013)
            var across:=(b-a).cross(eye.z).normalized()*thick
            line(a,b,across,Color(1,.82,.59,bright*.65))
            line(a,b,across*3.,Color(1,.84,.68,bright*.18))
        sweep=Rules.CLIP_MAX_AGE-clip.age if clip.active else 0.
        if not clip.active:
            if not clip.complete:miss()
            token.hide()
    if pass_time>0.:
        pass_time=maxf(0.,pass_time-dt)
        pass_pos+=pass_dir*dt*720.
        response.show_at(pass_pos,pass_dir,1.)
        star(pass_pos,1.55,Color(1,.48,.2,pass_time/.54),eye)
    if incoming>0. and is_instance_valid(opponent):
        var f:=1.-incoming/3.5
        var pos:=opponent.position.lerp(player.position,pow(f,1.5))
        var blend:=smoothstep(0.,.165,f)
        if _attached_reply:pos=_reply_start.origin.lerp(pos,blend)-_reply_start.basis.y*.64*sin(blend*PI)
        var d:=maxf(1.,pos.distance_to(player.position)*.004)
        var dir:=(player.position-pos).normalized()
        if dir!=Vector3.ZERO:response.show_at(pos,dir,d)
        if _attached_reply and blend<1.:response.basis=Transform3D(_reply_start.basis,Vector3.ZERO).interpolate_with(Transform3D(response.basis,Vector3.ZERO),blend).basis
        star(pos,1.4*d,Color(1,.26,.1,.95),eye)
        line(pos,pos-dir*6*d,eye.y*.15*d,Color(1,.35,.15,.65))
    if embers.age<Cinders.LIFE:embers.draw(self,dt,player,eye,reduced)
    if distant_embers.age<Cinders.LIFE:distant_embers.draw(self,dt,player,eye,reduced)
    if glint>0:
        var age:=1.-glint/.55
        var rad:=maxf(4.,player.position.distance_to(end)*.032)
        star(end,rad*(1.-age),Color(1,.85,.45,1.-age),eye)
        for i in 24:
            var a:=i*TAU/24.
            var v:Vector3=(eye.x*cos(a)+eye.y*sin(a))*rad*(1.+.38*sin(i*35.))
            line(end+v*age,end+v*age*.62,eye.y*rad*.025,Color(1,.52,.17,1.-age))
            star(end+v*age,rad*.10,Color(1,.74,.38,1.-age),eye)
        glint=maxf(0.,glint-dt)
    painter.surface_end()
