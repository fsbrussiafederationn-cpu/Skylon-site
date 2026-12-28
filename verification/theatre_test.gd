extends SceneTree
## Fly through the old map boundary. Check the streamed triangles, home
## replenishment, independent checkpoints, map input, and optional GL frames.
const Book=preload("res://career/profiles.gd")
const Plan=preload("res://sortie/plan.gd")
const Zone=preload("res://sortie/frontier.gd")
var g
var a
var f
var passed:=0
var failed:=0
var gl:bool=DisplayServer.get_name()!="headless"
var out:=OS.get_environment("W")+"/out/"
func _initialize():call_deferred("run")
func check(v:bool,n:String):
    if v:passed+=1
    else:
        failed+=1
        if failed<12:push_error(n)

func picture(name:String):
    if not gl:return
    g._follow(.2)
    g.hud.queue_redraw()
    for i in 3:await process_frame
    await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(out+"mode-"+name+".jpg",.95)

func load_scene():
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame

func launch(zone:int,kind:int):
    g.select_vehicle(1)
    g.region=zone
    g.free_flight=true
    g.range_mode=true
    g.mission=-1
    g.slalom=false
    g.practice_start=1
    g.weather=0
    g.quality=1
    g.simulation=0
    g.sortie.preset(1).fab=kind
    await g.launch()
    a=g.arena
    f=g.sortie.field
    g.set_physics_process(false)
    check(g.phase=="flight" and a and f and a.stock==Plan.STOCK[kind],"launch")
    check(g.player.airborne,"start")
    check(f.sites.size()==20,"all target coordinates")

func verify_current(p:Vector3):
    var cell:=Vector2i(floori(p.x/Zone.CELL),floori(p.z/Zone.CELL))
    if f._inside(cell):return
    check(f.tiles.has(cell),"streamed before player crosses "+str(cell))
    if not f.tiles.has(cell):return
    var m:MeshInstance3D=f.tiles[cell]
    var verts:PackedVector3Array=m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
    var uv:Vector3=(p-m.position)/Zone.STEP
    var x:=clampi(floori(uv.x),0,Zone.N-1)
    var z:=clampi(floori(uv.z),0,Zone.N-1)
    var u:=uv.x-x
    var v:=uv.z-z
    var i:=x+(Zone.N+1)*z
    var r:=verts[i+1].y
    var s:=verts[i+Zone.N+1].y
    var y:float=verts[i].y*(1.-u-v)+u*r+v*s if u+v<=1. else verts[i+Zone.N+2].y*(u+v-1.)+r*(1.-v)+s*(1.-u)
    check(absf(g._ground(p)-maxf(-12.,y))<.055,"ground triangles "+str(cell))

func tour():
    var here:=Vector3(0.,4200.,0.)
    var original:float=g.dynamics.fuel
    for target:Vector3 in [Vector3(0.,4200.,-141100.),Vector3(140180.,4200.,-140250.),Vector3(129840.,4200.,143800.),Vector3(0.,4200.,0.)]:
        while here.distance_to(target)>2.:
            here=here.move_toward(target,61.)
            g.player.position=here
            f.stream(here)
            if int(here.x+here.z)%23==0:verify_current(here)
            if maxi(absi(roundi(here.x)),absi(roundi(here.z)))>31800:
                g._edge(.1)
                check(not g.returning,"no turn at old map edge")
        check(f.tiles.size()+f.spare.size()==64,"fixed terrain pool")
    g.player.position=Vector3(150002.,2300.,-11900.)
    g._edge(.2)
    check(g.returning,"turn at new theatre boundary")
    g.player.position=Vector3.ZERO
    g._edge(.2)
    check(not g.returning,"return cancelled")
    check(g.dynamics.fuel==original,"survey has no effect on state")
    for pos in f.sites:
        f.stream(pos,true)
        check(absf(g._ground(pos)-pos.y)<.05,"level apron")
        verify_current(pos)
    print("[Theatre] streamed ",f.generated," tiles on ",f.get_child_count()," nodes")

func strike(index:int):
    var position:Vector3=a.centers[index]
    g.player.air_start(g.kind,position+Vector3.UP*510.,0.)
    g.gear_down=false
    g.last_air=true
    f.stream(position,true)
    a.tick(.08)
    var shift:Vector3=position-a.preview_point
    shift.y=0.
    g.player.position+=shift
    a.tick(.07)
    g.cam_frame=g.player.basis.get_rotation_quaternion()
    g.altitude=g.player.position.y-position.y
    g._follow(.25)
    g._mechanisms(.016,Vector2.ZERO,0.)
    check(a.ready_to_drop,"release available")
    if gl:await picture("arrival")
    var was:int=a.hp[index]
    g.action("drop")
    check(a._falls.size()==1,"real button")
    if a._falls.is_empty():return
    var t:float=a._falls.back().duration
    check(t>5.,"visible drop")
    a.tick(t-.06)
    check(a.hp[index]==was,"no early impact")
    a.tick(.12)
    check(a.hp[index]==maxi(0,was-Plan.DAMAGE[a.fab]),"precise event")
    if gl:
        for i in 14:a.tick(.086)
        await picture("plume")

func run():
    if FileAccess.file_exists(Book.dir()+Book.MAIN):
        push_error("Use an isolated, empty user directory")
        quit(1)
        return
    await load_scene()
    await launch(0,1)
    if not gl:tour()
    g.action("chart")
    check(g.map_visible and g.paused,"open chart")
    var m=g.screen
    if gl:await picture("chart")
    for i in 20:
        check(m._hit(m._pt(a.centers[i]))==i,"chart hit "+str(i))
    m._choose(19)
    check(a.selected==19 and a.nearest==19 and not a.homeward,"remote target")
    m._choose(-1)
    check(a.homeward,"home")
    m._choose(7)
    m.back()
    await process_frame
    await strike(7)
    check(a.hp[7]==2,"half remaining")
    check(g.save_state()==OK,"save")
    g.to_menu()
    g.queue_free()
    await process_frame
    await process_frame
    await load_scene()
    await launch(0,2)
    check(a.hp[7]==2 and a.stock==2 and a.cleared==0,"restore a different payload with prior damage")
    await strike(7)
    check(a.hp[7]==0 and a.cleared==1,"one cleared")
    g.to_menu()
    await process_frame
    await launch(3,0)
    check(a.hp[7]==4 and a.cleared==0,"independent records")
    check(g.sortie.data.arena.has(0) and g.sortie.data.arena[0][7]==0,"other region retained")
    if not gl:tour()
    g.to_menu()
    g.queue_free()
    await process_frame
    await create_timer(.48).timeout
    print("[Theatre] ",passed," passed, ",failed," failed")
    quit(int(failed>0))
