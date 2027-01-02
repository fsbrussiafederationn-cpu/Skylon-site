extends SceneTree
var g
var checks:=0
var failed:=0
const DT:=1./60.
func _initialize():call_deferred("run")
func check(result:bool,what:String):
    checks+=1
    if not result:
        failed+=1
        push_error(what)

func snap(key:String):
    var dir:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    if dir.is_empty():return
    if is_instance_valid(g.world):g.world.reset_physics_interpolation()
    if is_instance_valid(g.hud):g.hud.queue_redraw()
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(dir+key+".jpg",.96)

const Rack=preload("res://flight/wing_display.gd")
const Stores=preload("res://systems/air_stores.gd")
const Fleet=preload("res://fleet/catalog.gd")

func run():
    var rack:=Rack.new()
    root.add_child(rack)
    rack.setup(1,false)
    for config in [1,3,7]:
        for side in 2:
            for used in 4:
                for tip in [true,false]:
                    rack.configure(config,301,2)
                    var capacity:=rack.capacity
                    for i in used:rack.pop()
                    var initial:=rack.loaded
                    rack.separate(side,tip,4.745)
                    var kept:=rack.loaded
                    var omit:int=(16 if tip else 21)<<side
                    check(kept==(initial&~omit),"only damaged slots lost")
                    for i in rack.count:check(rack.key_at(i)==(2 if rack.slots[i].x<0. else 301),"same type")
                    var left:=rack.count
                    rack.repair()
                    check(rack.capacity==capacity and rack.count==left and rack.loaded==kept,"repair restores empty stations only")
                    for i in capacity-left:rack.complete()
                    check(rack.count==capacity and rack.multimesh.visible_instance_count==capacity/2 and rack.extra.multimesh.visible_instance_count==capacity/2,"balanced full load")
                    rack.reset()
                    var first:=rack.pop()
                    check(first.x>0. and rack.key_at(rack.count-1)==2,"reset restores station order")
    rack.free()
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.kind=1
    g.mission=-1
    g.sortie.preset(1).seek=2
    await g.launch()
    g.action("skip")
    var rack2=g.craft.wing
    var live=g.sortie.live
    var service=g.turnaround
    check(rack2.count==6 and live.round_id()==301,"mixed start")
    rack2.separate(0,true,4.745)
    check(rack2.count==5 and live.round_id()==301,"lost left tip does not turn right missile into a radar missile")
    check(rack2.pop().x==rack2.anchors[5].x and live.round_id()==301,"right real launch")
    rack2.separate(1,false,0.)
    check(rack2.count==2 and live.round_id()==2 and rack2.multimesh.visible_instance_count==0,"only left stores")
    g.phase="runway"
    g.player.airborne=false
    g.throttle=0.
    g.player.position=Vector3(0.,.12,12.)
    g.player.speed=0.
    service.tick(g,1.)
    check(not service.active,"wait for structural repairs")
    rack2.repair()
    service.tick(g,1.)
    check(service.active and service._truck_stores.primary==301 and service._truck_stores.extra.multimesh.visible_instance_count==1 and service._truck_stores.multimesh.visible_instance_count==3,"truck carries missing types only")
    for j in 4:
        var key:int=rack2.key_at(rack2.count)
        var mask:int=rack2.loaded
        service.tick(g,19.)
        check(service._mobile_key==key and service.mobile.visible,"correct model on crane")
        service.tick(g,41.)
        check(mask!=rack2.loaded and rack2.count==3+j,"one physical missile every minute")
    check(rack2.loaded==63,"fully restored")
    g._clear()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[asymmetric_load] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
