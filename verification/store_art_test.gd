extends SceneTree
# Confirm that a selected shape survives the entire round trip rather than
# merely changing the preflight picture. No network or GLB files at runtime.
const Model=preload("res://flight/comet.gd")
const Stores=preload("res://systems/air_stores.gd")
const Fleet=preload("res://fleet/catalog.gd")
const Wing=preload("res://flight/wing_display.gd")
const DT:=1./60.
var g
var checks:=0
var bad:=0
var output=OS.get_environment("PREVIEW_TEST_OUTPUT")
func _initialize():call_deferred("run")
func check(v:bool,msg:String):
    checks+=1
    if not v:
        push_error(msg)
        bad+=1

func snap(name_:String):
    if output.is_empty() or DisplayServer.get_name()=="headless":return
    if g.world:g.world.reset_physics_interpolation()
    for i in 4:
        if is_instance_valid(g.screen):g.screen.queue_redraw()
        await RenderingServer.frame_post_draw
    root.get_texture().get_image().save_jpg(output+name_+".jpg",.96)

func catalog():
    var unique:={}
    var reachable:={}
    for family in Stores.FAMILIES:
        for i in Stores.FAMILIES[family].size():
            var key:int=family*100+i+1
            var id:=Model.finish(key)
            check(Model.shape(key)==Model.SHAPES[id] and Model.enamel(key)==Model.enamel(Model.SAMPLES[id]),"material "+str(key))
            check(id!=0 or key==301,"no fallback "+str(key))
            reachable[id]=true
    for i in Model.SAMPLES.size():
        var m:Mesh=Model.SHAPES[i]
        check(Model.finish(Model.SAMPLES[i])==i,"atlas cell "+str(i))
        unique[m.get_rid()]=true
        var region:=m.get_aabb()
        check(absf(region.end.z-2.1)<.02 and region.size.x<1.34 and region.size.y<1.34,"mount "+str(i))
        if i>0:
            var a:=m.surface_get_arrays(0)
            var tris:int=a[Mesh.ARRAY_INDEX].size()/3
            check(tris<=2000 and tris>=60 and m.get_surface_count()==1,"single surface mobile budget")
            if i==14 or i==19:check(tris==(656 if i==14 else 1642),"attributed GLBs")
    check(unique.size()==28 and reachable.size()==28,"all 28 meshes are distinct and in use")
    for craft in Fleet.JETS:
        var w:=Wing.new()
        w.setup(craft,false)
        root.add_child(w)
        for mask in 8:
            var config:={"hardpoints":mask,"round_id":0,"seek":2}
            w.load_plan(craft,config)
            var n:=w.capacity
            check(w.primary==Stores.standard(craft) and w.alternate==Stores.standard(craft,true),"correct pair")
            check(w.multimesh.mesh==Model.shape(w.primary) and w.extra.multimesh.mesh==Model.shape(w.alternate),"mixed shapes")
            for j in n:
                var a:MultiMesh=w.multimesh if w.count%2==0 else w.extra.multimesh
                var at:=w.slots[w.count-1]
                check(a.mesh==Model.shape(Stores.resolve(craft,config,w.count)),"next mesh at "+str(j))
                check(w.pop()==at and w.count==n-j-1,"popped the correct slot")
            for j in n:w.complete()
            check(w.count==n,"mixed count restored")
        w.configure(7,503)
        check(w.count==6 and w.extra.multimesh.visible_instance_count==0 and w.multimesh.mesh==Model.shape(503),"back to single")
        w.free()

func run():
    catalog()
    root.size=Vector2i(1280,588)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.free_flight=false
    g.mission=-1
    g.select_vehicle(1)
    g.sortie.preset(1).seek=2
    g.sortie.preset(1).round_id=0
    g.screen._click("ops")
    g.screen._click("seek")
    await snap("pair")
    g.screen._click("round_202")
    await snap("catalog")
    g.screen._click("ops_back")
    g.screen._click("ops_done")
    await g.launch()
    await physics_frame
    g.action("skip")
    var wing=g.craft.wing
    var p=g.player
    var crew=g.turnaround
    var view=g.comet_view
    var fx=g.sparks
    var key:=Stores.standard(1)
    var alt:=Stores.standard(1,true)
    check(wing.primary==key and wing.alternate==alt and crew._truck_stores.alternate==alt,"actual mixed launch")
    if bad>0:
        quit(1)
        return
    g.phase="flight"
    p.air_start(1,Vector3(0.,1720.,1010.),0.)
    g.gear_down=false
    g.cam_frame=Quaternion.IDENTITY
    g._mechanisms(2.5,Vector2.ZERO,0.)
    g._follow(1.)
    g.hud.hide()
    g.camera.position=p.position+Vector3(-10.,-3.8,-13.6)
    g.camera.look_at(p.position+Vector3(0.,2.,1.))
    await snap("mixed")
    var objects:=get_node_count()
    for j in 6:
        g.tag_cd=0.
        var id:=alt if j%2==1 else key
        var origin:Vector3=p.transform*wing.slots[wing.count-1]
        g.action("tag")
        check(wing.count==5-j and fx.clip.round_id==id and fx.token.mesh==Model.shape(id) and fx.token.position.is_equal_approx(origin),"selected missile launches visibly")
        for t in 9:
            p.position+=p.velocity*DT
            view.advance(DT)
            fx.tick(DT,p,g.camera.basis,view)
        var a=view._artwork
        # This stress fixture skips the normal five-second cooldown.
        # Only the newest repeats fit in the deliberately bounded pool.
        var retired:=maxi(0,j-view._slots.size())
        var primary:=(j+1)/2-(retired+1)/2
        var secondary:=j/2-retired/2
        check(a.multimesh.visible_instance_count==primary and a.extra.multimesh.visible_instance_count==secondary,"earlier flights retain their shape at "+str(j))
        if j==1:
            var pos:Vector3=fx.token.position
            g.camera.position=pos+Vector3(-4.3,-1.45,-4.75)
            g.camera.look_at(pos)
            g.camera.fov=43.
            await snap("release")
    check(get_node_count()==objects,"no flight allocation")
    g.phase="runway"
    p.reset_runway(1)
    p.position=Vector3(0.,.12,320.)
    g.throttle=0.
    crew.tick(g,.001)
    for i in 6:
        var id:=alt if i%2==0 else key
        crew.tick(g,27.)
        check(crew.mobile.visible and crew.mobile.mesh==Model.shape(id),"crane matches next rail")
        var rack=crew._truck_stores
        check(rack.multimesh.visible_instance_count+rack.extra.multimesh.visible_instance_count==5-i,"truck queue")
        crew.tick(g,33.)
        check(wing.count==i+1,"one minute per slot")
    check(get_node_count()==objects,"no mixed rearm allocation")
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.4).timeout
    print("[Store art] ",checks," checks, ",bad," failures")
    quit(int(bad>0))
