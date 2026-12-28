extends SceneTree
# Continuity of the visual slots, the airborne animation and the timed effects.
const Model=preload("res://planes/aircraft.gd")
const Fleet=preload("res://fleet/catalog.gd")
var bad:=0
var checks:=0
var output=OS.get_environment("PREVIEW_TEST_OUTPUT")
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func snap(g,label):
    if output.is_empty():return
    g.world.reset_physics_interpolation()
    for i in 3:await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+label+".jpg",.95)
func run():
    var craft=Model.new()
    root.add_child(craft)
    for id in Fleet.COUNT:
        craft.setup(id)
        craft.show_slots()
        check((craft.wing!=null)==Fleet.jet(id),"all jets only")
        if not craft.wing:continue
        var unit=craft.wing
        var nodes:int=unit.get_child_count()
        for i in 3:
            var a:Vector3=unit.pop()
            var b:Vector3=unit.pop()
            check(a.x>0. and a.is_equal_approx(b*Vector3(-1,1,1)),"symmetric")
        check(unit.pop().is_zero_approx() and unit.count==0,"no negatives")
        for _i in 8:unit.complete()
        check(unit.count==6 and unit.get_child_count()==nodes,"pooled cap")
    craft.queue_free()
    root.size=Vector2i(1280,720)
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=1
    g.free_flight=false
    g.quality=1
    g.mission=-1
    await g.launch()
    g.phase="flight"
    g.player.air_start(1,Vector3(0,1640,1010),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    g.hud.hide()
    var wing=g.craft.wing
    var sparks=g.sparks
    var clip=sparks.token
    var initial:Transform3D=g.player.transform
    var back:Transform3D=g.camera.transform
    g.camera.position=g.player.position+Vector3(14.,-4.,12.5)
    g.camera.look_at(g.player.position+Vector3(0,2,1.))
    await snap(g,"wings")
    for j in 6:
        g.tag_cd=0.
        g.player.transform=initial*Transform3D(Basis(Vector3.FORWARD,j*.64),Vector3.ZERO)
        var at:Transform3D=g.player.transform*Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*wing.SCALE),wing.slots[5-j])
        g.action("tag")
        check(wing.count==5-j and clip.visible,"one prop consumed")
        check(at.is_equal_approx(clip.transform),"instant pose continuity even in a roll")
        var frames:=32 if j==0 else 8
        var before:Vector3=clip.position
        for k in frames:
            g.player.position+=g.player.velocity/60.
            sparks.tick(1./60.,g.player,g.camera.basis)
            check(clip.position.distance_to(before)<12.,"smooth visual step")
            before=clip.position
        if j==0:
            g.camera.position=g.player.position+Vector3(14.,-4.,12.5)
            g.camera.look_at(g.player.position+Vector3(0,2,1.))
            await snap(g,"release")
    g.tag_cd=0.
    g.action("tag")
    check(g.tag_cd==0. and wing.count==0,"no seventh charge")
    var bot
    for p in g.traffic._pilots:
        if p.wing:
            bot=p
            check(p.wing.count==6,"fresh npc slots")
    var q=bot.wing.pop()
    sparks.begin_reply(bot.node,q)
    check(sparks.response.position.is_equal_approx(bot.node.transform*q) and bot.wing.count==5,"other origin")
    g.traffic.respawn(g.traffic.bots.find(bot.node))
    check(bot.wing.count==6,"new npc")
    g.player.transform=initial
    g.camera.transform=back
    sparks.sweep=0.
    sparks.incoming=0.
    g.action("flare")
    for frame in 302:
        sparks.tick(1./60.,g.player,g.camera.basis)
        if frame in [114,205]:
            check(sparks.painter.get_surface_count()==1,"persistent fan")
            await snap(g,"embers"+str(frame))
    check(sparks.painter.get_surface_count()==0,"fade out fully")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.5).timeout
    print("[Wing] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
