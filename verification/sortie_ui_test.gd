extends SceneTree
## Touch-zone smoke test and optional in-engine gallery. Use a clean test profile.
const Profiles=preload("res://career/profiles.gd")
var g
var s
var fails:=0
var checks:=0
var gl:bool=DisplayServer.get_name()!="headless"
var out:=OS.get_environment("W")+"/out/"
var prefix:="ui"
func _initialize():call_deferred("run")
func check(v:bool,n:String):
    checks+=1
    if not v:
        push_error(n)
        fails+=1
func press(key:String):
    if gl and not s.buttons.has(key):
        check(false,"Invisible key %s on %s"%[key,s.panel])
        return
    s._click(key)
    await shots()
func shots(label:=""):
    if not gl:
        await process_frame
        return
    for i in 2:await process_frame
    await RenderingServer.frame_post_draw
    if label!="":
        var names=s.buttons.keys()
        print(label,"  zones ",names.size())
        for i in names.size():
            var r:Rect2=s.buttons[names[i]]
            check(Rect2(Vector2.ZERO,s.size).grow(1.).encloses(r),"%s offscreen %s"%[label,names[i]])
            for j in i:
                check(not s.buttons[names[j]].intersects(r.grow(-1.5)),"%s overlap %s / %s"%[label,names[i],names[j]])
        root.get_texture().get_image().save_jpg(out+prefix+label+".jpg",.95)
func run():
    if FileAccess.file_exists(Profiles.dir()+Profiles.MAIN):
        push_error("Use an isolated, empty user directory")
        quit(1)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=[11,12,13,14,15,16]
    g.gold=25000
    s=g.screen
    prefix="ui"+str(int(root.size.x))+"-"
    await shots("Home")
    s._click("hangar")
    s._select(13)
    await shots("Hangar")
    await press("ops")
    await shots("Kit")
    var cfg=g.sortie.preset(13)
    await press("pair1")
    check(cfg.hardpoints==5,"inner rack untouched")
    await press("tanks")
    check(cfg.hardpoints==1 and s.display_plane.wing.count==2,"conflict protection")
    await press("fab2")
    check(cfg.fab==2,"fab selected")
    await press("slot1")
    await press("opstab1")
    await shots("Systems")
    await press("view")
    check(g.sortie.data.strict==1,"cockpit")
    await press("opstab2")
    await shots("Crew")
    await press("module0")
    await shots("Confirm")
    await press("buy_op")
    check(g.sortie.modules(13)[0]==1 and g.gold==24750,"airframe cost")
    await press("opstab3")
    await press("branch2")
    await shots("Development")
    await press("opstab4")
    await press("ray")
    await press("part5")
    await shots("Xray")
    check(s.board16.finish.modules.size()==6,"six modules")
    await press("paint_mode")
    await shots("Skin")
    await press("opstab5")
    await shots("Scenarios")
    await press("page2")
    await press("cell0")
    await press("brush4")
    await press("cell18")
    await shots("Editor")
    var m=s.board16.missions
    check(m.cells[0]==1 and m.cells[18]==4,"editor")
    check(m.send_to("user://loc.pzmap") and m.read_from("user://loc.pzmap"),"map export import")
    await shots("MapConfirm")
    await press("yes")
    await press("page1")
    await press("district")
    await press("cell17")
    await shots("Mission")
    check(m.cfg.district==0 and 17 in m.cfg.points,"mission data")
    await press("ops_back")
    await press("ops_back")
    s.deck.open(s,3)
    await shots("Bombs")
    await press("fab_1")
    check(g.sortie.preset(13).fab==1,"type from planner")
    s._click("back")
    s._click("shop")
    s.shop.inspect(s,16)
    await shots("Props")
    s.shop.inspect(s,14)
    await shots("Jets")
    s._click("back")
    s._click("credits")
    await shots("Credits")
    g.queue_free()
    await create_timer(.45).timeout
    print("[SortieUI] ",checks," checks, ",fails," failures")
    quit(int(fails>0))
