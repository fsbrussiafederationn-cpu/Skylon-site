extends SceneTree
# Drive the actual viewport input path. Check rays in the original screen
# basis, not the sign of a variable stored by the touch recognizer.
var g
var checks:=0
var failed:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1
func press(at:Vector2,down:bool,id:=3):
    var touch:=InputEventScreenTouch.new()
    touch.position=at
    touch.index=id
    touch.pressed=down
    root.push_input(touch,true)
func move_to(at:Vector2):
    var drag:=InputEventScreenDrag.new()
    drag.position=at
    drag.index=3
    root.push_input(drag,true)
func point(dir:Vector2,reverse:bool,hz:int):
    var center:Vector2=g.hud.size*.5
    g.hud.clear_input()
    g.looking=Vector2.ZERO
    g._follow(.3)
    g._follow(.3)
    var base:Basis=g.camera.basis
    var tag:="cam %d, %.0f Hz, swipe %s, invert %s, reverse %s"%[g.distance_mode,hz,dir,g.invert,reverse]
    press(center,true)
    move_to(center+dir*94.)
    for i in int(.24*hz):g._follow(1./hz)
    var ray:Vector3=-g.camera.basis.z
    var sy:float=-ray.dot(base.y)
    var sx:float=ray.dot(base.x)
    check(g.hud.looking and g.hud.stick==Vector2.ZERO,"owns only camera "+tag)
    if dir.y!=0.:
        check(sy*dir.y*(-1 if reverse else 1)>.014,"vertical direction "+str(sy)+" "+tag)
        check(absf(sx)<.02,"no sideways drift "+tag)
    else:check(sx*dir.x>.015,"horizontal direction "+str(sx)+" "+tag)
    press(center+dir*94.,false)
    var target:Vector2=g.hud.look
    for i in hz:g._follow(1./hz)
    check(not g.hud.looking and target.length()>.1 and g.looking.distance_to(target)<.006,"angle held "+tag)
    g._follow(18.99)
    check(g.hud.look==target and g.looking.distance_to(target)<.006,"no premature reset "+tag)
    g._follow(.11)
    check(g.hud.look.length()>target.length()*.75 and g.hud.look.length()<target.length(),"smooth start "+tag)
    for i in 2*hz:g._follow(1./hz)
    check(g.hud.look==Vector2.ZERO and g.camera.basis.z.dot(base.z)>.999,"recenter "+tag)
func run():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
    g.select_vehicle(1)
    g.free_flight=true
    g.practice_start=1
    await g.launch()
    g.player.air_start(g.kind,Vector3(0,3400,0),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.clock=37.
    var prefs:Dictionary=g.up.mobile.prefs
    for mode in 5:
        g.distance_mode=mode
        for invert in [false,true]:
            g.invert=invert
            for hz in [30,60,120]:
                for dir in [Vector2.DOWN,Vector2.UP,Vector2.RIGHT,Vector2.LEFT]:point(dir,false,hz)
        prefs.reverse_view_y=true
        point(Vector2.DOWN,true,60)
        prefs.reverse_view_y=false
    g.distance_mode=0
    g._follow(.3)
    var center:Vector2=g.hud.size*.5
    var stick:Vector2=g.hud._pad+Vector2(50.,0.)
    press(stick,true,1)
    press(center,true)
    move_to(center+Vector2.DOWN*310.)
    g._follow(.4)
    check(g.hud.stick.x>.4 and -g.camera.basis.z.y<-.93,"steer and turn head independently")
    press(center+Vector2.DOWN*310.,false)
    press(stick,false,1)
    g.hud.clear_input()
    g.looking=Vector2.ZERO
    # Two quick flicks, uninterrupted touch, new gesture during home easing.
    for j in 2:
        press(center,true)
        move_to(center+Vector2.RIGHT*86.)
        press(center+Vector2.RIGHT*86.,false)
    check(g.hud.look.x< -1.3,"back-to-back swipes accumulate without a physics frame")
    g._follow(19.99)
    press(center,true)
    for i in 30:g._follow(1.)
    check(g.hud.looking and g.looking.x< -1.3,"held finger cannot time out")
    move_to(center+Vector2.DOWN*73.)
    press(center+Vector2.DOWN*73.,false)
    g._follow(19.99)
    check(g.hud.look.y>.4,"new gesture restarts timer")
    g._follow(.34)
    var shown:Vector2=g.looking
    press(center,true)
    check(g.hud.look.distance_to(shown)<.0001,"grab the displayed angle during return")
    move_to(center+Vector2.RIGHT*46.)
    press(center+Vector2.RIGHT*46.,false)
    g._follow(2.)
    var held:Vector2=g.hud.look
    g._follow(17.)
    check(g.hud.look==held and held.x<shown.x-.3,"interrupt return then hold")
    g.action("pause")
    g.resume()
    check(g.hud.look==held,"pausing leaves the view in place")
    for t in 2:
        press(center,true)
        press(center,false)
    check(g.hud.look==Vector2.ZERO,"manual double tap")
    g._follow(2.)
    g.hud.clear_input()
    g.looking=Vector2.ZERO
    prefs.fixed=true
    press(center,true)
    move_to(center+Vector2.DOWN*94.)
    press(center+Vector2.DOWN*94.,false)
    g._follow(1.)
    g._follow(26.)
    check(g.camera.basis.z.y>.4,"persist downward view")
    var both:Rect2=g.hud._buttons.left.merge(g.hud._buttons.right)
    press(both.get_center(),true)
    check(g.hud.rudder==0. and not g.hud.looking,"pedals neutral without orbit")
    move_to(both.get_center()+Vector2(26.,0.))
    check(g.hud.rudder>0. and g.hud.rudder<.45,"gentle yaw")
    move_to(both.get_center()-Vector2(96.,0.))
    check(g.hud.rudder<-.98,"full pedal deflection")
    press(both.get_center(),false)
    g._clear()
    g.queue_free()
    for i in 6:await process_frame
    print("[View] ",checks," checks, failures ",failed)
    # Let the dummy mixer drain the final queued audio block before quit.
    await create_timer(.18,true,false,true).timeout
    quit(1 if failed>0 else 0)
