extends SceneTree
## OpenGL test. Run with a fresh XDG_DATA_HOME. No touch is simulated
## until the two test helicopters have been unlocked in a disposable profile.
const Plan=preload("res://sortie/plan.gd")
const Profiles=preload("res://career/profiles.gd")
var g
var s
var steps:=0
var count:=0
var output:=OS.get_environment("RACK_OUTPUT")
var saved:={}

func _initialize():
    call_deferred("_run")

func require(v:bool,msg:String):
    if not v:
        push_error(msg+" (panel "+str(s.panel)+", step "+str(steps)+")")
        quit(1)
    return v

func frame():
    await process_frame
    await RenderingServer.frame_post_draw

func picture(name_:String):
    if output.is_empty() or name_ in saved:return
    var image:=root.get_texture().get_image()
    require(image.save_jpg(output+"/"+name_+".jpg",.95)==OK,"Save "+name_)
    saved[name_]=true

func tap(key:String):
    if not require(s.buttons.has(key),"Missing "+key+" in "+str(s.buttons.keys())):return
    var box:Rect2=s.buttons[key]
    if not require(Rect2(Vector2.ZERO,s.size).encloses(box),"Outside "+key):return
    if not require(s._key_at(box.get_center())==key,"Covered "+key):return
    for press in [true,false]:
        var event:=InputEventScreenTouch.new()
        event.index=3
        event.position=box.get_center()
        event.pressed=press
        root.push_input(event,true)
    steps+=1
    await frame()

func pages(craft:int):
    await tap("ops")
    picture("board"+str(craft))
    await tap("seek")
    var rack=s.board16.rack_view
    var seen:={}
    var before:int=s.board16.config.round_id
    for tab in range(1,3 if craft==3 else 5):
        await tap("filter_"+str(tab))
        if not require(rack.visible and rack._tab==tab,"Filter "+str(tab)):return
        # A filter may reopen a later page if the installed round is on it.
        for prev in rack._page:await tap("older")
        for page in ceili(rack._list.size()/float(rack.PAGE)):
            if page>0:await tap("newer")
            if not require(rack._page==page,"Next "+str(tab)):return
            for i in range(page*rack.PAGE,mini(rack._list.size(),(page+1)*rack.PAGE)):
                var key:int=rack._list[i]
                if not require(key not in seen,"Duplicate "+str(key)):return
                seen[key]=true
                await tap("round_"+str(key))
                if not require(rack._selected==key and s.board16.config.round_id==before,"Browse "+str(key)):return
                if key in [1901,3407,1701,1004]:picture("round"+str(key))
    if not require(seen.size()==(10 if craft==3 else 70),"Missing rounds"):return
    count+=seen.size()
    await tap("ops_back")
    require(not rack.visible and s.board16.config.round_id==before,"Cancel")
    var chosen:=1003 if craft==3 else 1901
    await tap("seek")
    await tap("round_"+str(chosen))
    await tap("apply")
    if not require(not rack.visible and s.board16.config.round_id==chosen,"Apply"):return
    await tap("seek")
    require(rack._installed==chosen and rack._selected==chosen,"Reopen")
    await tap("ops_back")
    await tap("ops_done")
    if not require(s.panel=="hangar","Return to hangar"):return
    print("[Touch] ",g.vehicle_name()," ",seen.size()," options, selection ",chosen," accepted")

func _run():
    if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists(Profiles.INDEX):
        push_error("Use a fresh XDG_DATA_HOME for this test")
        quit(1)
        return
    for slot in 3:
        for name_ in [Profiles.MAIN,Profiles.BACKUP]:
            if FileAccess.file_exists(Profiles.dir(slot)+name_):
                push_error("Refusing to overwrite an existing pilot profile")
                quit(1)
                return
    if DisplayServer.get_name()=="headless":
        push_error("Use an OpenGL display")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=[3,4]
    s=g.screen
    await frame()
    await frame()
    await tap("hangar")
    await tap("plane1")
    await pages(1)
    await tap("shelf_right")
    await tap("plane3")
    await pages(3)
    if not require(g.sortie.preset(1).round_id==1901 and g.sortie.preset(3).round_id==1003,"Separate aircraft"):return
    var file:=ConfigFile.new()
    if not require(Profiles.read(file)==OK,"Read the disposable profile"):return
    var fresh:=Plan.new()
    fresh.restore(file.get_value("sortie","profile",{}))
    if not require(fresh.preset(1).round_id==1901 and fresh.preset(3).round_id==1003,"Stored rounds"):return
    print("[Touch] Saved profile verified for both aircraft")
    print("[Touch] ",DisplayServer.window_get_size()," ",steps," touch pairs, ",count," selections passed")
    # Give the final UI click time to finish on the audio thread.
    await create_timer(.48).timeout
    g.queue_free()
    await create_timer(.35).timeout
    await process_frame
    quit(0)
