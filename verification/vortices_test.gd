extends SceneTree
# Position, intensity, interpolation and lifetime checks for both wing ribbons.
const Aircraft=preload("res://planes/aircraft.gd")
const Player=preload("res://flight/player.gd")
const Vortices=preload("res://scenery/wing_vortices.gd")
const DT:=1./60.
var p:=Player.new()
var trails:=Vortices.new()
var checked:=0
var failed:=0
var kind:=0

func _initialize():call_deferred("_start")

func check(ok:bool,label:String):
    checked+=1
    if not ok:
        failed+=1
        push_error("Wing condensation %d: %s"%[kind,label])

func fly(speed:float,humid:=0.,pitch:=0.):
    p.rotate_object_local(Vector3.RIGHT,pitch)
    p.speed=speed
    p.velocity=-p.basis.z*speed
    p.position+=p.velocity*DT
    trails.advance(p,kind,DT,humid,0.)

func _start():
    root.add_child(p)
    p.add_child(trails)
    for k in 3:
        kind=k
        var fast:=65. if k==2 else 265.
        p.air_start(k,Vector3(28000.,800.,-26500.),0.)
        for i in 45:fly(30.)
        check(not trails.visible,"slow airspeed")
        for i in 90:fly(fast)
        check(trails.visible and trails._gain>.255,"dry high-speed trail")
        check(trails.mesh.get_surface_count()==1 and trails._length==32,"bounded single draw")
        var tip:Vector3=Vortices.TIPS[k]
        var faces:PackedVector3Array=Aircraft.BODY_MODELS[k].get_faces()
        for side in 2:
            var anchor:=Vector3(tip.x*(-1. if side==0 else 1.),tip.y,tip.z)
            var found:=false
            for vertex in faces:
                if anchor.distance_squared_to(vertex)<.003:
                    found=true
                    break
            check(found,"emitter on outer edge of mesh")
            var head:=trails._points[side*Vortices.COUNT]
            check(Vector3(head.x,head.y,head.z).distance_to(anchor)<.01,"attached at map edge")
        var dry:=trails._gain
        for i in 36:fly(fast,1.)
        check(trails._gain>dry+.1,"moist air")
        for i in 45:fly(fast)
        var old:Vector3=p.transform*tip
        for i in 18:fly(fast,0.,.008)
        check(trails._gain>dry+.1,"turn")
        var track:=trails._points[Vortices.COUNT+18]
        var then:Vector3=p.transform*Vector3(track.x,track.y,track.z)
        check(then.distance_to(old)<.01,"curved track keeps world positions")
        var previous:=trails._gain
        fly(30.)
        check(trails._gain<previous and trails._gain>.8*previous,"gradual fade")
        for i in 140:fly(30.)
        check(not trails.visible and trails._length==0,"fade complete")
        for i in 15:fly(fast)
        p.position.x-=500.
        fly(fast)
        check(not trails.visible and trails._length==1,"jump discarded")
        for i in 15:fly(fast)
        p.reset_physics_interpolation()
        check(not trails.visible and trails._length==0,"checkpoint")
        for i in 15:fly(fast)
        p.airborne=false
        fly(fast)
        check(not trails.visible and trails._length==0,"touchdown")
    p.free()
    print("[Wing vortices] ",checked," checks, ",failed," failed")
    quit(int(failed>0))
