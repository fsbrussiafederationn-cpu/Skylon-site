extends SceneTree
# Cold start, the real loader thread, audio hand-off and a second run skipped
# with the Android touch path. Require a disposable profile for the mute test.
const Splash=preload("res://lobby/ident.tscn")
const Profile=preload("res://career/profiles.gd")
var bad:=0
var checks:=0
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        bad+=1
func run():
    var virgin:=Profile.read(ConfigFile.new())!=OK
    for i in 2:
        if i==1 and not virgin:break
        var intro=Splash.instantiate()
        root.add_child(intro)
        current_scene=intro
        intro.set_process(false)
        await process_frame
        intro._process(.01)
        intro._process(.01)
        check(intro._playing and not intro._finished and intro._requested,"cold launch")
        if i==0:
            check(not virgin or intro.engine.playing,"jet sound")
            for j in 35:intro._process(.1)
            var t:float=intro._age
            intro._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
            intro._process(2.)
            check(intro._age==t and intro.engine.stream_paused,"paused ident")
            intro._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
            for j in 34:intro._process(.1)
            check(not intro._finished and intro._age>6.8 and intro._age<7.,"finishes at seven seconds")
        else:
            check(not intro.engine.playing and intro._level==0.,"saved mute before menu")
            var tap:=InputEventScreenTouch.new()
            tap.pressed=true
            tap.position=Vector2(374.,163.)
            root.push_input(tap)
            check(intro._skip>=0.,"real input dispatch to skip")
        for j in 1200:
            if not is_instance_valid(intro) or intro._finished:break
            intro._process(.05)
            if intro._finished:break
            await process_frame
        await process_frame
        await process_frame
        var app=current_scene
        check(not is_instance_valid(intro) and is_instance_valid(app) and app.scene_file_path=="res://main.tscn","one handoff")
        if not is_instance_valid(app) or app.scene_file_path!="res://main.tscn":
            quit(1)
            return
        var music=app.sound._layers.hangar
        check(app.phase=="menu" and app.screen.panel=="" and music.stream is AudioStreamMP3 and music.stream.loop and music.stream.get_length()>60.,"menu with complete loop")
        if virgin:
            if i==0:
                app.volume=0.
                check(app.save_state()==OK,"save mute for next launch")
            else:check(app.volume==0.,"mute preserved")
        current_scene=null
        app.queue_free()
        await process_frame
        await process_frame
    await create_timer(.25).timeout
    print("[Cold start] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
