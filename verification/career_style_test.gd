extends SceneTree
# godot --headless --script verification/career_style_test.gd
# Set PASSPORT_CAPTURE to an existing absolute directory for rendered screenshots.
const Hangar=preload("res://career/hangar.gd")
class Pilot extends "res://verification/hangar_test.gd".Game:
    var badge:=5

var panel:Hangar
var g:=Pilot.new()
var checks:=0
var failures:=0

func _initialize():call_deferred("_start")

func expect(ok:bool,what:String):
    checks+=1
    if ok:return
    failures+=1
    push_error(what)

func redraw(label:=""):
    panel.queue_redraw()
    for frame in 2:await process_frame
    var folder:=OS.get_environment("PASSPORT_CAPTURE")
    if folder!="" and label!="" and DisplayServer.get_name()!="headless":
        await RenderingServer.frame_post_draw
        var image:=root.get_texture().get_image()
        expect(image.save_png(folder.path_join(label+".png"))==OK,"export screenshot")
    for key in panel._hit:
        var r:Rect2=panel._hit[key]
        expect(panel._which(panel._center+r.get_center())==key,"ambiguous button "+key)
        expect(Rect2(-panel._center,panel.size).encloses(r),"clipped button "+key)

func tap(key:String):
    expect(panel._hit.has(key),"missing button "+key)
    if not panel._hit.has(key):return
    var event:=InputEventScreenTouch.new()
    event.index=3
    event.position=panel._center+panel._hit[key].get_center()
    event.pressed=true
    panel._input(event)
    event.pressed=false
    panel._input(event)
    await redraw()

func _start():
    g.career.setup(g)
    g.gold=1465
    g.xp=915
    g.service.atlas=[0]
    g.service.sorties=8
    g.service.visit=g.service.day
    g.service.streak=1
    g.service.longest=1
    g.records._earned={"takeoff":true,"route":true}
    g.callsign="SOKOL"
    panel=Hangar.new()
    panel.game=g
    root.add_child(panel)
    await redraw("passport")
    expect(panel._hit.has("tab/0"),"career tab rendered")
    await tap("category/2")
    await redraw("patches")
    await tap("select/4")
    await tap("save")
    expect(panel._confirm and g.gold==1465,"confirmation before spending")
    await tap("back")
    expect(not panel._confirm and g.gold==1465,"cancel spending")
    await tap("category/1")
    await tap("select/1")
    await tap("save")
    expect(g.service.banner==1 and g.gold==1465,"free banner")
    await tap("stamp/4")
    expect(panel._explore and panel._district==4,"stamp opens correct region")
    await tap("explore")
    await tap("award/0")
    await redraw("choose_medal")
    expect(not panel._hit.has("pin/1"),"unearned medal not selectable")
    await tap("pin/0")
    await tap("award/1")
    expect(not panel._hit.has("pin/0"),"duplicate unavailable")
    await tap("pin/2")
    expect(g.service.pins==[0,2,-1],"pin two medals")
    await tap("award/0")
    await tap("pin/-1")
    expect(g.service.pins==[-1,2,-1],"remove pin")
    await tap("tab/3")
    expect(panel.page==3,"season tab")
    await tap("tab/0")
    expect(panel.page==0,"career tab")
    panel.queue_free()
    await process_frame
    print("[Career UI] %d checks, %d failures"%[checks,failures])
    quit(int(failures>0))
