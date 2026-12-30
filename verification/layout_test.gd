extends SceneTree
# Exercise real touch/mouse dispatch without modifying a player's profile.
const HUD=preload("res://flight/hud.gd")
const Editor=preload("res://flight/layout_editor.gd")
class Pilot extends RefCounted:
    var layout:Dictionary={}
    var hud
    var phase:="flight"
    var paused:=false
    var kind:=0
    var free_flight:=false
    var saves:=0
    var last:=""
    var throttle:=0.
    func save_state():saves+=1
    func action(key:String):last=key

var g:=Pilot.new()
var canvas:=Control.new()
var editor
var checks:=0
var failures:=0
func _initialize():call_deferred("_start")
func expect(ok:bool,label:String):
    checks+=1
    if not ok:
        failures+=1
        push_error(label)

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

func mouse(a:Vector2,b:Vector2):
    for i in 3:
        var e:InputEventMouse=InputEventMouseMotion.new() if i==1 else InputEventMouseButton.new()
        if i!=1:
            e.button_index=MOUSE_BUTTON_LEFT
            e.pressed=i==0
        e.position=a if i==0 else b
        root.push_input(e,true)

func open():
    g.paused=true
    editor=Editor.new()
    editor.game=g
    canvas.add_child(editor)

func ensure(e):
    for key in e._buttons:
        expect(e._valid(key,e._buttons[key]),"Invalid "+key+" at "+str(e._buttons[key])+" viewport "+str(canvas.size))
    for k in e._tools:
        for key in e._buttons:
            expect(not e._tools[k].intersects(e._buttons[key]),"Toolbar collision "+k+"/"+key)

func _start():
    canvas.size=Vector2(1280,720)
    root.add_child(canvas)
    g.hud=HUD.new()
    g.hud.game=g
    canvas.add_child(g.hud)
    g.hud.hide()
    open()
    await process_frame
    ensure(editor)
    var center:Vector2=editor._buttons.gear.get_center()
    var to:=Vector2(406,477)
    contact(center,true)
    move(to)
    contact(to,false,1,true)
    expect(editor._draft.is_empty(),"cancelled drag")
    drag(center,editor._pad)
    expect(editor._draft.is_empty(),"reject overlap")
    contact(center,true)
    contact(editor._tools.save.get_center(),true,2)
    contact(editor._tools.save.get_center(),false,2)
    expect(g.saves==0,"ignore second finger")
    move(to)
    contact(to,false)
    expect(editor._buttons.gear.get_center().distance_to(to)<4.,"drag gear")
    click("cancel")
    await process_frame
    expect(g.layout.is_empty() and not is_instance_valid(editor),"cancel working copy")
    open()
    var standard=editor._buttons.duplicate()
    for key in standard:
        if key=="skip":click("taxi")
        var orig:Rect2=standard[key]
        var pos:Vector2=Vector2(130,420) if key=="stick" else Vector2(390,385) if key=="throttle" else Vector2(403,478)
        drag(orig.get_center(),pos)
        expect(editor._buttons[key].get_center().distance_to(pos)<4.,"move "+key)
        click("reset")
        click("flight")
    click("mirror")
    expect(editor._pad.x>1000. and editor._buttons.throttle.get_center().x<120,"mirror")
    expect(editor._buttons.left.position.x<editor._buttons.right.position.x,"pedal order")
    ensure(editor)
    click("reset")
    expect(standard==editor._buttons,"reset")
    click("taxi")
    var skip_pos:=Vector2(195,300)
    mouse(editor._buttons.skip.get_center(),skip_pos)
    expect(editor._buttons.skip.get_center().distance_to(skip_pos)<4.,"mouse taxi control")
    click("flight")
    drag(center,to)
    click("save")
    await process_frame
    expect(g.layout.has("skip") and g.layout.has("gear") and g.saves==1,"save")
    expect(g.hud._buttons.gear.get_center().distance_to(to)<4.,"hot reload")
    # Keep hidden while testing event handling directly.
    expect(g.hud._hit(to)=="gear" and g.hud._hit(center)=="orbit","hitboxes follow controls")
    g.phase="taxi"
    expect(g.hud._hit(skip_pos)=="skip","skip moved in taxi")
    g.phase="flight"
    open()
    expect(editor._buttons.gear==g.hud._buttons.gear,"reopen")
    for dims in [Vector2(1440,720),Vector2(1610,720),Vector2(1280,840),Vector2(1280,720)]:
        canvas.size=dims
        await process_frame
        ensure(editor)
    expect(editor._buttons.gear.get_center().distance_to(to)<4.,"restore same position")
    editor.back()
    await process_frame
    expect(g.saves==1,"back cancels")
    g.layout={"gear":Vector2(NAN,NAN),"invalid_key":true,"brake":"broken","tag":Vector2(99,99)}
    open()
    ensure(editor)
    click("reset")
    click("save")
    expect(g.layout.is_empty(),"reset persists")
    await process_frame
    canvas.free()
    g.hud=null
    print("[Layout] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
