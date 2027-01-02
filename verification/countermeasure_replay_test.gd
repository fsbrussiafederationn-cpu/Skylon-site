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

const Replay=preload("res://flight/replay.gd")
const Library=preload("res://traffic/library.gd")
const Tape=preload("res://flight/recorded_tracks.gd")

func review(clip:Dictionary={}):
    var v=Replay.new()
    v.game=g
    v.archive=clip
    root.add_child(v)
    v.set_process(false)
    return v

func run():
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.kind=1
    g.free_flight=false
    g.mission=-1
    g.sortie.data.realism=1
    await g.launch()
    g.action("skip")
    g.phase="flight"
    var p=g.player
    p.air_start(1,Vector3(0.,2600.,-3800.),0.)
    g.gear_down=false
    g.altitude=2580.
    g.last_air=true
    g.throttle=.61
    g.cam_frame=p.basis.get_rotation_quaternion()
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(.2)
    var live=g.sortie.live
    var set_piece=g.sector
    var air=g.sparks
    var base:Vector3=set_piece.centers[0]
    var wing=g.traffic.bots[0]
    p.position=base+Vector3(0.,120.,227.)
    p.velocity=Vector3(0.,0.,-87.)
    var eye:=base+Vector3(22.,132.,208.)
    set_piece._move(DT)
    wing.position=p.position+Vector3(44.,13.,-24.)
    g.recorder.begin(g)
    var later:=Vector3.ZERO
    var wreck:=Vector3.ZERO
    var sample_time:=0.
    for i in 420:
        if i==12:
            live.cfg.counter=2
            live._defend()
        if i==35:air.distant_embers.open(wing,false,true)
        if i==50:
            p.rotate_y(.59)
            p.velocity=Vector3(-53.,1.,-70.)
        p.position+=p.velocity*DT
        var cam:Vector3=eye.lerp(base+Vector3(119.,187.,259.),smoothstep(103.,212.,i))
        var aim:Vector3=p.position.lerp(base+Vector3(12.,102.,160.),.24).lerp(base,smoothstep(103.,212.,i))
        g.camera.look_at_from_position(cam,aim,Vector3.UP)
        if i==93:air.start_effect(null,p,Vector3(3.,.5,2.),301)
        if i==119:live.sections.detach(p,1,p.velocity)
        if i==128:
            wreck=set_piece._positions[0]
            set_piece._strike(0,5)
            set_piece._damage(0,2,base)
        if i==180:set_piece._damage(0,2,base+Vector3.RIGHT*7.)
        live.sections.tick(DT)
        set_piece._move(DT)
        set_piece._update_sites(p.position,DT,false)
        if i==145:later=set_piece._positions[1]
        if i==186:live._strips.hide()
        air.tick(DT,p,g.camera.basis)
        g.recorder.tick(g,DT)
        if i==79:sample_time=g.recorder.now
    var score:int=g.score
    var pose:Transform3D=p.transform
    var original:Vector3=set_piece._positions[1]
    g.paused=true
    g.activate_preview(true)
    var v=review()
    var fx=v._effects
    if not fx:
        check(false,"recorded effects")
        quit(1)
        return
    var field=fx.field
    check(field!=set_piece and not set_piece.visible and field.visible,"independent field")
    check(fx.active==0 and not fx.strips.visible and field.hp[0]==4,"no future samples")
    check(v._events.any(func(f):return "ЛТЦ" in f.marker),"countermeasure event marker")
    v.seek(sample_time)
    check(fx.active>=16 and fx.strips.visible,"two dispensers and strips")
    check(fx.brush.painter.get_surface_count()==1,"single surface for sparks")
    var points:PackedVector3Array
    if DisplayServer.get_name()!="headless":
        points=fx.brush.painter.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var tanks:Vector3=field._positions[0]
    var amount:int=fx.active
    await snap("01-flares")
    v.seek(1.78)
    check(fx.rockets.size()==2 and fx.rockets[0].visible and fx.rockets[0].paint_key==301,"flying store")
    await snap("02-launch")
    v.seek(2.4)
    check(fx.scrap.size()==10 and fx.scrap[0].visible and fx.scrap[0].mesh,"falling wing")
    check(field.hp[0]==2 and field._health[0]==0 and field._health[1]!=0,"partial damage")
    check(field._positions[0].distance_to(wreck)<.05 and field._positions[1].distance_to(later)<.7,"stopped and moving vehicles")
    v.seek(6.8)
    check(fx.active==0 and not fx.strips.visible and field.hp[0]==0,"end state")
    check(not field._blocks[0][0][2].visible and field._blocks[0][2].visible,"ruins")
    await snap("03-wreck")
    v.seek(sample_time)
    check(field._blocks[0][0][2].visible and not field._blocks[0][2].visible and field._blocks[0][1].visible,"restore roofs and beacon")
    check(field._positions[0].distance_to(tanks)<.05,"patrol replayed by stamp")
    check(not fx.scrap[0].visible,"before the wing detached")
    check(fx.active==amount and fx.strips.visible,"rewind does not consume any charges")
    if points.size()>0:check(fx.brush.painter.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==points,"identical flare geometry")
    check(g.score==score and set_piece._positions[1]==original and p.transform==pose and set_piece.hp[0]==0,"live sortie frozen")
    v._in=1.
    v._out=6.9
    var file:String=v.save_clip()
    var clip:=Library.read_clip(file)
    check(not file.is_empty() and not clip.is_empty(),"trimmed archive verified")
    if clip.is_empty():
        quit(1)
        return
    check(clip.fx.has("hot") and clip.fx.has("remote") and clip.fx.has("field") and clip.fx.has("objects"),"channels")
    check(clip.fx.hot.size()<12,"sparse birth track")
    check(clip.rows[0].size()==22,"row compatible")
    check(Tape.valid({},1) and not Tape.valid({"field":[[0,PackedVector3Array([Vector3.ONE])]]},1),"old and malformed clips")
    check(not Tape.valid({"hot":[[0,PackedVector3Array([Vector3.ZERO,Vector3.ZERO,Vector3.INF,Vector3.ZERO])]]},1),"invalid flares")
    check(not Tape.valid({"hot":[[1,PackedVector3Array()],[0,PackedVector3Array()]]},2),"unordered keys")
    v.back()
    await process_frame
    check(set_piece.visible and not is_instance_valid(fx),"close and release")
    g.activate_preview(false)
    g.paused=false
    g._clear()
    await process_frame
    var saved=review(clip)
    saved.seek(1.42)
    check(saved._effects.scrap[0].visible,"saved fragment")
    saved.seek(0.)
    check(saved._effects.active>=14 and saved._effects.field.hp[0]==4,"cut starts during flare")
    saved.seek(5.2)
    check(saved._effects.active==0 and saved._effects.field.hp[0]==0,"archive timeline")
    saved.seek(sample_time-clip.rows[0][0])
    check(saved._effects.active==amount and saved._effects.field._positions[0].distance_to(tanks)<.05,"saved flare and patrol")
    saved.back()
    await process_frame
    print("[Film] ",var_to_bytes(clip).size()," bytes / ",clip.rows.size()," frames")
    if not file.is_empty():DirAccess.remove_absolute(Library.folder()+file)

    g.queue_free()
    await create_timer(.2).timeout
    print("[countermeasure_replay] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
