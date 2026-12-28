extends SceneTree
var g
var bad:=0
var checks:=0
var output:=""
const DT:=1./60.
func _initialize():call_deferred("run")
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(msg)
func advance(n:int):
    for j in n:
        g.traffic.tick(DT,g.player.position,g.player.velocity)
        g.air_effects.tick(DT)
        g._closest()
func snap(key:String):
    if output.is_empty():return
    g.hud._physics_process(DT)
    g.world.reset_physics_interpolation()
    for j in 3:
        g.hud.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+key+".jpg",.96)
func run():
    output=OS.get_environment("PREVIEW_TEST_OUTPUT")
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.kind=1
    g.quality=1
    g.mission=-1
    await g.launch()
    g.phase="flight"
    g.notice_time=0.
    g.hint=""
    g.altitude=1310.
    g.clock=30.
    g.alert_time=600.
    g.player.air_start(1,Vector3(0,1640,1010),0.)
    g.cam_frame=Quaternion.IDENTITY
    g.gear_down=false
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    var a=g.air_effects
    var pilots=g.traffic._pilots
    var bot=pilots[0].node
    var origin:Vector3=g.player.position
    for j in pilots.size():pilots[j].node.position=origin+Vector3(6400+j*90,80,0)
    bot.position=origin+Vector3(-102,6,-160)
    pilots[0].yaw=1.5
    pilots[0].course=Vector3.RIGHT
    pilots[0].speed=124.
    bot.set_meta("round_health",30)
    a.tick(DT)
    check(a.clouds.visible_instance_count==0,"threshold")
    bot.set_meta("round_health",28)
    bot.set_meta("round_hp",1)
    advance(29)
    check(a.clouds.visible_instance_count>=5 and a.debris.visible_instance_count==0,"trail, no debris before defeat")
    await snap("trail")
    var stamp:int=g.sound._blast_index
    var subject:Vector3=bot.position
    g.bot_out(bot)
    g.bot_out(bot)
    check(g.score==1 and g.nearest!=bot and bot.visible and g.sound._blast_index!=stamp,"single award + audible effect")
    check(a._lines[0].contains(g.traffic.callsign(bot)),"feed")
    advance(13)
    check(a.clouds.visible_instance_count>2 and a.debris.visible_instance_count>0,"smoke and debris")
    check(subject.distance_to(bot.position)>1. and bot.visible and bot.get_meta("round_hp")==0,"tumble")
    await snap("burst")
    advance(120)
    check(not bot.visible and g.score==1,"delay before rejoin")
    advance(191)
    check(bot.visible and bot.get_meta("round_hp")==3 and bot.get_meta("round_health")==100 and pilots[0].down<0.,"rejoin")
    check(a.clouds.visible_instance_count==0 and a.debris.visible_instance_count==0,"no lingering debris")
    var start:int=a.get_child_count()
    for j in 20:
        a.boom(pilots[j].node,j)
        a.tick(DT)
        check(a.clouds.visible_instance_count<=a.MAX_CELLS and a.debris.visible_instance_count<=a.BITS*a.BURSTS,"fixed pools")
    check(a.get_child_count()==start,"no growing scene")
    g.score=4
    g.bot_out(pilots[1].node)
    var balance:int=g.gold
    check(g._victory_time>0. and g.phase=="end" and g.reward==150,"immediate win")
    for t in 75:g._physics_process(DT)
    check(g._victory_time<=0. and g.gold==balance and g.screen.panel=="end","last clip does not pay twice")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.48).timeout
    print("[Air FX] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
