extends SceneTree
# This test uses touch input and restarts the entire game scene. Isolate pilot.cfg.
const DT:=1./60.
var g
var editor
var checks:=0
var failures:=0
var backup:=""
var fixture:=false
func _initialize():call_deferred("_start")
func expect(ok:bool,label:String):
    checks+=1
    if not ok:
        failures+=1
        push_error(label)
func _finalize():
    if fixture:
        var file:=ProjectSettings.globalize_path("user://pilot.cfg")
        if FileAccess.file_exists(file):DirAccess.remove_absolute(file)
        if backup!="":DirAccess.rename_absolute(backup,file)
func boot():
    if is_instance_valid(g):
        g.queue_free()
        await process_frame
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
func contact(p:Vector2,down:bool,id:=1,canceled:=false):
    var e=InputEventScreenTouch.new()
    e.position=p
    e.index=id
    e.pressed=down
    e.canceled=canceled
    root.push_input(e,true)

func move(p:Vector2,id:=1):
    var e=InputEventScreenDrag.new()
    e.position=p
    e.index=id
    root.push_input(e,true)

func drag(a:Vector2,b:Vector2):
    contact(a,true)
    move(b)
    contact(b,false)

func click(k:String):
    var pos:Vector2=editor._tools[k].get_center()
    drag(pos,pos)

func _start():
    var file:=ProjectSettings.globalize_path("user://pilot.cfg")
    if FileAccess.file_exists(file):
        backup=file+".mobile"+str(Time.get_ticks_usec())
        if DirAccess.rename_absolute(file,backup)!=OK:
            quit(2)
            return
    fixture=true
    await boot()
    g.screen._click("profile")
    g.screen._click("edit")
    await process_frame
    var field:LineEdit=g.screen.name_field
    var tap:=field.get_rect().get_center()
    contact(tap,true)
    contact(tap,false)
    await process_frame
    expect(field.has_focus() and field.is_editing(),"keyboard focus")
    field.text="Пилот 7"
    g.screen._click("confirm_name")
    g.screen.back()
    g.screen._click("settings")
    g.screen._click("layout")
    await process_frame
    editor=g.screen.editor
    var dst:=Vector2(406,477)
    var center:Vector2=editor._buttons.gear.get_center()
    drag(center,dst)
    click("save")
    await process_frame
    expect(g.layout.has("gear") and not is_instance_valid(g.screen.editor),"saved layout")
    g.screen._click("tune")
    g.screen._click("inc6")
    g.screen._click("dec7")
    g.screen._click("inc0")
    g.screen._click("done")
    g.screen._click("instruments")
    expect(g.instruments==[true,false,true,true,true,false,true,false,false,false],"attitude scale enabled by default")
    g.screen._click("set0")
    expect(not g.instruments[0],"can disable attitude scale")
    for j in 10:
        if not g.instruments[j]:g.screen._click("set"+str(j))
    g.screen.back()
    g.screen._click("weather")
    g.screen._click("set2")
    g.screen.back()
    g.screen._click("mix")
    g.screen._click("dec1")
    g.screen.back()
    g.screen.back()
    g.screen._click("events")
    g.screen._click("dot1")
    g.screen._click("next")
    g.screen._click("contracts")
    g.screen._click("set2")
    g.screen.back()
    g.screen.back()
    await boot()
    expect(g.callsign=="Пилот 7" and g.contract==2 and g.weather==2,"stored identity and mode")
    expect(g.profile()[0]==5 and g.profile()[6]==125 and g.profile()[7]==54,"stored controls")
    expect(g.instruments.count(true)==10 and is_equal_approx(g.mix_values[1],.9),"saved mixer and instruments")
    g.screen._click("plane1")
    expect(g.profile()==g.Settings.DEFAULT,"separate tune for each plane")
    g.screen._click("plane0")
    g.screen._click("start")
    g.screen._click("launch")
    for j in 6:await process_frame
    expect(g.phase=="flight" and g.expedition!=null,"training mission loaded")
    expect(g.hud._hit(dst)=="gear" and g.hud._hit(center)=="orbit","reload hitboxes")
    expect(not g.gear_down,"air start")
    contact(dst,true)
    contact(dst,false)
    expect(g.gear_down,"actual touch after restart")
    for j in 85:g._physics_process(DT)
    g.action("pause")
    await process_frame
    var pose:Transform3D=g.camera.transform
    var lens:float=g.camera.fov
    var time:float=g.clock
    g.screen._click("photo")
    var photo=g.screen.editor
    for j in 5:
        photo._do("preset")
        photo._do("filter")
        photo._do("plus")
        photo._do("tool")
        expect(g.camera.transform.is_finite() and g.camera.fov>10,"photo camera")
    photo._do("grid")
    photo._do("clean")
    expect(photo._grid and photo._hide,"clean frame")
    photo.back()
    photo.back()
    await process_frame
    expect(g.camera.transform.is_equal_approx(pose) and g.camera.fov==lens and g.hud.visible,"restore exact lens")
    g.screen._click("replay")
    await process_frame
    g.screen.editor.back()
    await process_frame
    expect(g.clock==time and g.camera.transform.is_equal_approx(pose) and g.paused,"replay restore")
    g.screen._click("layout")
    editor=g.screen.editor
    await process_frame
    click("reset")
    click("save")
    await process_frame
    g.resume()
    expect(g.layout.is_empty() and g.hud._hit(center)=="gear","pause reset applies immediately")
    g.queue_free()
    await create_timer(.8).timeout
    print("[Mobile UI] ",checks," checks, ",failures," failures")
    quit(int(failures!=0))
