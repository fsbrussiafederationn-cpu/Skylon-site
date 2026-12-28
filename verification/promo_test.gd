extends SceneTree
# Isolated simulated pilots. No test assets are exported.
var g
var s
var checks:=0
var failures:=0
var output=OS.get_environment("FLEET_SHOTS")
var gl=DisplayServer.get_name()!="headless"
const Store=preload("res://career/profiles.gd")
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        failures+=1
func pilot():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    s=g.screen
func show_page(k:String):
    for i in 3:await process_frame
    if gl and not output.is_empty():
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_jpg(output+"/"+k+".jpg",.958)
func tap(k:String):
    if not gl:
        s._click(k)
        return
    check(s.buttons.has(k),"missing "+k)
    if not s.buttons.has(k):return
    for press in [true,false]:
        var e=InputEventScreenTouch.new()
        e.position=s.buttons[k].get_center()
        e.index=1
        e.pressed=press
        root.push_input(e,true)
func run():
    for idx in 3:
        if FileAccess.file_exists(Store.dir(idx)+Store.MAIN):
            push_error("Use an isolated, empty user directory")
            quit(1)
            return
    pilot()
    g.gold=1465
    await show_page("home")
    tap("shop")
    await show_page("catalogue")
    tap("promo")
    await show_page("blank")
    check(s.panel=="promo" and is_instance_valid(s.name_field),"dialog")
    tap("redeem")
    await show_page("empty")
    check(s.edit_error!="" and g.gold==1465,"empty")
    s.name_field.text="Skylon0"
    tap("redeem")
    await show_page("invalid")
    check(s.edit_error!="" and g.gold==1465,"unknown")
    s.name_field.text="  Skylon "
    tap("redeem")
    await show_page("success")
    check(s._promo_done and g.gold==71465,"+70000")
    check(g.service.ledger.size()==1,"receipt")
    check(g.redeem_code("SKYLON")!="" and g.gold==71465,"repeat")
    tap("done")
    await show_page("balance")
    check(s.panel=="shop" and s.shop.preview==3,"back to store")
    check(g.buy_vehicle(4) and g.gold==51465,"purchase")
    g.free()
    await process_frame
    pilot()
    check(g.vehicle_id()==4 and g.gold==51465,"save and reopen")
    await show_page("renewed")
    tap("money_top")
    await show_page("wallet")
    tap("promo")
    await show_page("wallet_input")
    s.name_field.text="skylon"
    s.name_field.text_submitted.emit(s.name_field.text)
    await show_page("duplicate")
    check(s.edit_error.contains("уже") and g.gold==51465,"cannot reuse after update")
    tap("back")
    await show_page("leave")
    check(s.panel=="dossier" and s.tab==3 and not is_instance_valid(s.name_field),"return to wallet")
    g.free()
    await process_frame
    check(Store.select(1)==OK,"second profile")
    pilot()
    var old:int=g.gold
    check(g.redeem_code("sKyLoN")=="" and g.gold==old+70000,"second pilot")
    check(Store.peek(0).gold==51465,"first pilot unchanged")
    g.free()
    await create_timer(.48).timeout
    print("[Promo] ",checks," checks, ",failures," failures")
    quit(1 if failures>0 else 0)
