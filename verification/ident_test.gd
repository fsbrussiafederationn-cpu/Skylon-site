extends SceneTree
# Cold-start camera, typography timing and the original user audio.
const Scene=preload("res://lobby/ident.tscn")
var failed:=0
var checks:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failed+=1
func run():
    var output:=OS.get_environment("PREVIEW_TEST_OUTPUT")
    var clip:=OS.get_environment("INTRO_FRAMES")
    var frame:=0
    var movie:=not clip.is_empty()
    root.size=Vector2i(1280,720)
    var intro=Scene.instantiate()
    intro.preview=true
    root.add_child(intro)
    await process_frame
    check(intro.plane.model_id==1 and intro.plane._visual.get_child_count()>3,"3D Su-57")
    check(absf(intro.engine.stream.get_length()-7.)<.08 and not intro.engine.stream.loop,"seven second effect")
    check(intro._skip<0. and not intro._finished and intro.TITLE=="ПОЗЫВНОЙ" and intro.STUDIO=="SKYLON","titles")
    var moments:=[.0,.62,1.3,1.9,2.6,3.8,4.7,5.75,6.45,7.]
    for i in (210 if movie else moments.size()):
        var t:float=float(i)/30. if movie else moments[i]
        intro.seek(t)
        if t>=1.97 and t<=6.68:
            for z in [8.6,-9.6]:
                var pt:Vector2=intro.camera.unproject_position(intro.plane.to_global(Vector3(0.,2.3,z)))
                var safe:=Rect2(Vector2.ZERO,Vector2(intro.stage.size)).grow(-2.)
                check(safe.has_point(pt),"wing frame "+str(t)+" at "+str(pt))
        if (not output.is_empty() or movie) and DisplayServer.get_name()!="headless":
            await RenderingServer.frame_post_draw
            if i==0:await RenderingServer.frame_post_draw
            var image:=root.get_texture().get_image()
            if movie:image.save_png(clip+"/%04d.png"%frame)
            else:image.save_jpg(output+str(i)+".jpg",.96)
        frame+=1
    if not movie:
        for aspect in [Vector2i(1420,640),Vector2i(1024,768),Vector2i(1696,720),Vector2i(2400,1080)]:
            root.size=aspect
            await process_frame
            intro.seek(5.35)
            check(intro.stage.size.x<=1440,"bounded mobile intro")
            var frame_ratio:float=float(intro.stage.size.x)/intro.stage.size.y
            check(absf(frame_ratio-intro.size.x/intro.size.y)<.01,"square pixels")
            for z in [8.6,-9.6]:
                var pt:Vector2=intro.camera.unproject_position(intro.plane.to_global(Vector3(0.,2.3,z)))
                var norm:=pt/Vector2(intro.stage.size)
                check(norm.y>.32 and norm.y<.85 and norm.x>.035 and norm.x<.965,"clear titles "+str(norm))
            if not output.is_empty() and DisplayServer.get_name()!="headless":
                await RenderingServer.frame_post_draw
                await RenderingServer.frame_post_draw
                root.get_texture().get_image().save_jpg(output+str(aspect.x)+".jpg",.96)
    var tap:=InputEventScreenTouch.new()
    tap.pressed=true
    tap.position=Vector2(385,150)
    intro._input(tap)
    check(intro._skip==0.,"one tap to skip")
    intro.queue_free()
    await process_frame
    print("[Ident] ",checks," checks, ",failed," failures")
    quit(int(failed>0))
