extends RefCounted
## Screen-space feedback for a scripted arcade animation.
## The marker is decorative, it cannot choose, attract or follow a target.
const SHADE=Color("051423e2")
const WARM=Color("ffcc75")
const DIM=Color("dee5f2b1")

static func zone(h,point:Vector3)->Dictionary:
    var cam:Camera3D=h.game.camera
    var center:Vector2=h.size*.5
    var safe:Rect2=h._area.grow_individual(-54.,-105.,-54.,-146.)
    var local:=cam.to_local(point)
    var raw:=center
    var behind:=local.z>=-cam.near
    if behind:
        var away:=Vector2(local.x,-local.y)
        if away.length_squared()<.01:away=Vector2.DOWN
        raw+=away.normalized()*h.size.length()
    else:
        raw=cam.unproject_position(point)/Vector2(cam.get_viewport().size)*h.size
    var edge_only:=behind or not safe.has_point(raw)
    var angle:Vector2=(raw-center).normalized()
    if angle==Vector2.ZERO:angle=Vector2.DOWN
    var pt:=raw
    if edge_only:
        var edge:=safe.end
        if angle.x<0.:edge.x=safe.position.x
        if angle.y<0.:edge.y=safe.position.y
        pt=center+angle*minf(absf(edge.x-center.x)/maxf(absf(angle.x),.0001),absf(edge.y-center.y)/maxf(absf(angle.y),.0001))
    # Do not let an offscreen indication slide onto the tail, the attitude
    # scale or the warning text. A hollow outline distinguishes the proxy.
    var chase:bool=h.game.distance_mode in [0,1] and h.game.looking.length()<.23
    var scope:Rect2=h._reserved[5] if h._on(h.HORIZON) or h._on(h.VECTOR) else Rect2()
    var occluded:bool=chase and absf(pt.x-center.x)<160. and pt.y>center.y-40.
    if occluded or (scope.has_area() and scope.grow(38.).has_point(pt)):
        edge_only=true
        pt=Vector2(clampf(pt.x,center.x-162.,center.x+162.),center.y-128.)
    for j in 17:
        var test:=pt
        if j>0:
            var offset:=float((j+1)>>1)*40.*(1. if j%2 else -1.)
            test.x=clampf(test.x+offset,safe.position.x,safe.end.x)
        var box:=Rect2(test-Vector2(39.,39.),Vector2(78.,78.))
        if not h._clear_label(box) or box.intersects(h._mini_rect):continue
        if scope.has_area() and box.intersects(scope):continue
        var dir:Vector2=(raw-test).normalized() if edge_only and not behind else angle
        if dir.is_zero_approx():dir=angle
        return {"box":box,"dir":dir,"edge":edge_only or j>0,"point":raw,"behind":behind}
    return {}

static func _stroke(h,at:Vector2,r:float,a:float,b:float,color:Color):
    h.draw_arc(at,r,a,b,40,SHADE,5.2,true)
    h.draw_arc(at,r,a,b,40,color,2.4,true)

static func paint(h,point:Vector3,lit:bool,busy:Array[Rect2],progress:float=-1.):
    if not point.is_finite():return
    var info:=zone(h,point)
    if info.is_empty():return
    var at:Vector2=info.box.get_center()
    for taken in busy:
        if at.distance_squared_to(taken.get_center())<60.*60.:return
    busy.append(info.box)
    var active:=progress>=0.
    var ink:=Color("85f5dd") if active else (WARM if lit else DIM)
    if info.edge:
        var direction:Vector2=info.dir
        var theta:=direction.angle()
        _stroke(h,at,26. if active else 30.,theta+.48,theta+TAU-.48,ink)
        var q:=at+direction*34.
        var left:=direction.orthogonal()*7.
        var v:=PackedVector2Array([q-left-direction*7.,q,q+left-direction*7.])
        h.draw_polyline(v,SHADE,5.5,true)
        h.draw_polyline(v,ink,2.5,true)
    else:
        _stroke(h,at,24. if active else 30.,0.,TAU,ink)
        if not active:
            for d in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
                h.draw_line(at+d*23.,at+d*37.,SHADE,5.)
                h.draw_line(at+d*23.,at+d*37.,ink,2.4)
        if active and progress>.01:
            _stroke(h,at,19.,-PI*.5,TAU*progress-PI*.5,Color.WHITE)
        h.draw_circle(at,4.,SHADE)
        h.draw_circle(at,2.35,ink)
