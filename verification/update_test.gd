extends SceneTree
# Full scene, real touch events. Use an isolated user directory (check.sh).
var g
var checks:=0
var failures:=0
const DT:=1./60.
func _initialize(): call_deferred("_start")
func expect(valid:bool,label:String):
    checks+=1
    if not valid:
        push_error(label)
        failures+=1
func touch(id:int,at:Vector2,down:bool):
    var e:=InputEventScreenTouch.new()
    e.index=id
    e.position=at
    e.pressed=down
    root.push_input(e,true)
func press(key:String):
    var p:Vector2=g.hud._buttons[key].get_center()
    touch(1,p,true)
    touch(1,p,false)
func fly(n:int):
    for i in n: g._physics_process(DT)
func score_ticks(n:int):
    for i in n:
        g._closest()
        g._round(DT)
func _start():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.assist=true
    g.invert=false
    g.handling=.6
    g.practice_start=0
    await process_frame
    for i in range(1,5):
        g.screen._click("plane"+str(2 if i==4 else 1))
        g.screen._click("events")
        g.screen._click("dot1")
        g.screen._click("next")
        g.screen._click("back")
        g.screen._click("start")
        g.screen._click("launch")
        for frame in 5: await process_frame
        var p=g.player
        expect(g.phase=="flight" and not g.traffic and g.altitude>1450.,"safe practice spawn")
        expect(Vector2(p.position.x,p.position.z)==g.SECTORS[i]*10000.,"correct map quadrant")
        expect(p.velocity.normalized().dot(Vector3(-p.position.x,0,-p.position.z).normalized())>.999,"course to valley")
        press("chart")
        await process_frame
        var at:Vector3=p.position
        fly(65)
        expect(g.paused and g.map_visible and p.position==at,"chart pauses")
        var spot:Vector2=g.screen._origin+Vector2(560,500)*g.screen._factor
        touch(3,spot,true)
        touch(3,spot,false)
        expect(g.screen._spot.distance_to(Vector2(21200,16000))<.2,"chart relief pick")
        g.screen.back()
        await process_frame
        expect(not g.paused and not g.map_visible,"chart resume")
        press("acro")
        expect(p.acro,"touch acro")
        press("gear")
        press("flap")
        fly(34)
        if i<4:
            expect(p.gear>0 and p.gear<1 and p.flap>0 and p.flap<1,"gear and flap movement")
            fly(104)
            expect(p.gear==1. and p.flap==1.,"gear and flap deployed")
            press("gear")
            press("flap")
            fly(140)
            expect(p.gear==0. and p.flap==0.,"gear and flap stowed")
        else:
            expect(p.gear==1. and p.flap==0.,"fixed undercarriage")
        press("pause")
        g.screen._click("guide")
        var pages:int=g.screen._lessons().size()
        expect(pages>=3,"guide available on all aircraft")
        for j in pages:g.screen._click("guide_next")
        expect(g.screen.lesson==0 and g.paused,"pilot guide")
        g.screen.back()
        g.screen.back()
        await process_frame
        expect(not g.paused,"back from guide")
        if i==1:
            press("acro")
            var pad:Vector2=g.hud._pad+Vector2(0,90)
            touch(2,pad,true)
            var sky:Vector2=g.hud.size*.5
            touch(4,sky,true)
            var drag:=InputEventScreenDrag.new()
            drag.index=4
            drag.position=sky+Vector2(338,80)
            root.push_input(drag,true)
            fly(32)
            # A right/down swipe while pulling the stick should actually look
            # over the right shoulder and down, relative to the moving airframe.
            var sight:Vector3=Basis(g.cam_frame).inverse()*(-g.camera.basis.z)
            expect(sight.x>.29 and sight.y<-.46 and sight.z>.59 and g.hud.stick.y>.99 and g.hud.looking,"stick and look simultaneously "+str(sight))
            touch(4,drag.position,false)
            fly(55)
            expect(g.looking.length()>1. and g.hud.stick.y>.99,"stay over the shoulder without dropping stick")
            g.hud.center_view()
            fly(45)
            expect(g.looking.length()<.01 and g.hud.stick.y>.99,"manual return without dropping stick")
            g.throttle=1.
            var inverted:=false
            var max_delta:=0.
            for n in 1800:
                var old:Quaternion=g.camera.basis.get_rotation_quaternion()
                fly(1)
                max_delta=maxf(max_delta,old.angle_to(g.camera.basis.get_rotation_quaternion()))
                if g.camera.basis.y.y<-.93: inverted=true
                if inverted and g.camera.basis.y.y>.96: break
            print("[Camera] max change per frame %.3f degrees"%rad_to_deg(max_delta))
            expect(inverted and g.camera.basis.y.y>.96 and max_delta<.04 and g.phase=="flight","full touch loop, smooth camera at both poles")
            touch(2,pad,false)
        g.to_menu()
        await process_frame
    g.screen._click("plane0")
    # This fixture requires continuous illumination, unlike autonomous IR.
    g.sortie.preset(0).round_id=605
    g.free_flight=false
    g.screen._click("start")
    g.screen._click("launch")
    for frame in 4: await process_frame
    g.action("skip")
    g.player.air_start(0,Vector3(0,4600,0),0.)
    g.phase="flight"
    var fixture:Node3D=g.traffic.bots[0]
    fixture.position=Vector3(0,4600,-400)
    fixture.basis=Basis(Vector3.UP,PI)
    g._closest()
    expect(g.can_score and g.nearest==fixture,"face visible bot")
    score_ticks(90)
    g.focus_ring.rest[0]=120.
    g.action("tag")
    score_ticks(18)
    var wall:=StaticBody3D.new()
    var shape:=CollisionShape3D.new()
    shape.shape=BoxShape3D.new()
    shape.shape.size=Vector3(40,40,4)
    wall.position=Vector3(0,4600,-200)
    wall.add_child(shape)
    g.world.add_child(wall)
    await physics_frame
    await physics_frame
    score_ticks(3)
    expect(g.missed and g.sparks.lost and not g.can_score,"occlusion interrupts arcade score")
    wall.queue_free()
    await physics_frame
    score_ticks(16)
    expect(g.sparks.token.visible and g.sparks.other==null and g.can_score,"miss plays past reappeared bot")
    score_ticks(19)
    expect(g.score==0 and g.can_score and g.tag_target<0 and g.sparks.token.visible,"miss stays after reappearance")
    score_ticks(486)
    expect(not g.sparks.token.visible,"clip expired")
    g.action("tag")
    score_ticks(12)
    g.player.turn_course(PI)
    score_ticks(1)
    g.player.turn_course(PI)
    score_ticks(300)
    expect(g.score==0 and g.tag_target<0,"turn away and back still misses")
    g.hud.look=Vector2(PI,0.)
    g.hud.looking=true
    g._follow(1.)
    g.action("tag")
    score_ticks(170)
    expect(g.score==1,"free look independent of score")
    g.queue_free()
    await create_timer(.48).timeout
    print("[Update] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
