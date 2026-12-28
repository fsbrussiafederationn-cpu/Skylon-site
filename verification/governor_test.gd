extends SceneTree
## Use a disposable XDG_DATA_HOME like verification/check.sh.
## Run with --headless for all deterministic tests and real game transitions.
## A second run with a graphical driver and -- --poll-only exercises the actual
## frame sampler. Its intentional headless guard remains in production code.
const Governor=preload("res://systems/governor.gd")
const Graphics=preload("res://flight/graphics.gd")
const PREFS="user://pilot.cfg"
var checks:=0
var failures:=0
var initial_cap:=0

class Stub:
    extends RefCounted
    const Graphics=preload("res://flight/graphics.gd")
    var quality:=3
    var effective_quality:=0
    var fps_cap:=120
    var shadow_detail:=-1
    var foliage_detail:=-1
    var view_detail:=-1
    var thermal_guard:=true
    var adaptive:=true
    var phase:="flight"
    var paused:=false
    var starting:=false
    var live_preview:=false
    var surface:SubViewport
    var _rate:=-1
    var updates:=0
    var hints:Array[String]=[]
    var pane:={"size":Vector2i(1920,1080)}
    func get_window():return pane
    func apply_options():updates+=1
    func _say(s:String):hints.append(s)

class Battery:
    extends RefCounted
    var charge:=65
    var plugged:=false
    var request:=0
    func getIntProperty(id:int):
        request=id
        return charge
    func isCharging():return plugged

class Power:
    extends RefCounted
    var saver:=false
    var thermal:=1
    func isPowerSaveMode():return saver
    func getCurrentThermalStatus():return thermal

func check(ok:bool,what:String):
    checks+=1
    if not ok:
        failures+=1
        if failures<=15:push_error("[Governor] "+what)

func _initialize():
    initial_cap=Engine.max_fps
    call_deferred("_test")

func _limits():
    var g:=Stub.new()
    var sizes:=[Vector2i(1920,1080),Vector2i(2400,1080),Vector2i(3840,2160),
        Vector2i(3008,1440),Vector2i(854,480),Vector2i(643,351),Vector2i(1365,767)]
    for tier in 4:
        for quality in 4:
            for fps in Graphics.LIMITS:
                g.quality=quality
                g.fps_cap=fps
                var governor:=Governor.new()
                governor.thermal=[-1,2,3,4][tier]
                governor.apply(g)
                var label:="tier %d quality %d fps %d "%[tier,quality,fps]
                check(governor.level==tier,label+"thermal")
                check(governor.limit==mini(fps,[120,60,45,30][tier]),label+"limit")
                check(governor.grade==mini(quality,3-tier),label+"effective detail")
                check(g.effective_quality==governor.grade,label+"main grade")
                check(governor.shadow==governor.grade,label+"automatic shadows")
                check(is_equal_approx(governor.scale,[1.,.90,.80,.72][tier]),label+"scaling")
                check(g.fps_cap==fps and g.quality==quality,label+"preferences intact")
                for size:Vector2i in sizes:
                    g.pane.size=size
                    var native:=Graphics.dimensions(governor.grade,size)
                    var target:=governor.target(g)
                    check(target.x%2==0 and target.y%2==0,label+"even dimensions")
                    check(target.y>=mini(native.y,480) and target.y<=native.y and target.x<=native.x,label+"bounds")
                    check(absf(float(target.x)/target.y-float(native.x)/native.y)<.01,label+"aspect")
                    if tier==0 or native.y<=480:check(target==native,label+"native floor")
    g.pane.size=Vector2i(3840,2160)
    var expected:=[Vector2i(3840,2160),Vector2i(2304,1296),Vector2i(1536,864),Vector2i(922,518)]
    for i in 4:
        var gov:=Governor.new()
        gov.thermal=[0,2,3,4][i]
        g.adaptive=true
        gov.apply(g)
        check(gov.target(g)==expected[i],"4K step "+str(i))
        g.adaptive=false
        gov.apply(g)
        check(gov.target(g)==(Graphics.BOUNDS[3-i] if i<3 else expected[3]),"manual cap "+str(i))
    print("[Governor] 64 temperature/detail/rate combinations across 7 displays")

func _pressure():
    var g:=Stub.new()
    for guard in [true,false]:
        for heat in range(-1,7):
            var gov:=Governor.new()
            g.thermal_guard=guard
            gov.thermal=heat
            gov.apply(g)
            var wanted:=3 if heat>=4 else (maxi(0,heat-1) if guard else 0)
            check(gov.level==wanted,"thermal guard %s / %d"%[guard,heat])
            check((gov.reason=="")==(wanted==0),"thermal label")
    var battery:=Battery.new()
    var system:=Power.new()
    g.thermal_guard=true
    for charge in [-1,0,1,11,12,13,35,100]:
        for plugged in [false,true]:
            for saver in [false,true]:
                var gov:=Governor.new()
                gov._power=system
                gov._battery_service=battery
                system.saver=saver
                battery.charge=charge
                battery.plugged=plugged
                gov._read()
                gov.apply(g)
                var low:bool=charge>=0 and charge<=12 and not plugged
                check(battery.request==4 and gov.battery==charge,"battery level query")
                check(gov.level==(2 if low or saver else 0),"charge %d plugged %s saver %s"%[charge,plugged,saver])
    var pressure:=Governor.new()
    g.thermal_guard=false
    g.adaptive=false
    pressure.trim_memory()
    pressure.apply(g)
    check(pressure.low_memory and pressure.level==3,"critical memory with safeguards off")
    g.phase="menu"
    pressure.poll(g,89.)
    check(pressure.low_memory and pressure.limit==30,"memory warning still active")
    pressure.poll(g,3.2)
    check(not pressure.low_memory and pressure.level==0,"memory warning expires on next poll")
    g.thermal_guard=true
    g.adaptive=true
    var warm:=Governor.new()
    warm.thermal=3
    warm.apply(g)
    warm.thermal=0
    warm.poll(g,29.)
    check(warm.level==2,"cooldown floor")
    warm.poll(g,3.1)
    check(warm.level==0,"cooldown release")
    check(g.hints.is_empty(),"no in-flight warnings in menu")
    var notice:=Governor.new()
    g.adaptive=false # large synthetic cooling intervals must not be sampled as FPS
    g.phase="flight"
    notice.thermal=2
    notice.poll(g,.016)
    check(g.hints.size()==1 and g.hints[0].contains("60 FPS"),"in-flight cap identified")
    notice.poll(g,3.1)
    check(g.hints.size()==1,"no duplicate warnings")
    notice.thermal=0
    notice.poll(g,31.)
    check(g.hints.size()==2 and g.hints[1].contains("восстановлена"),"recovery hint")
    print("[Governor] Android power service doubles, memory pressure and cooling hold")

func _sample():
    var g:=Stub.new()
    var perf:=Governor.new()
    perf.apply(g)
    perf.sample_rate(22.,120)
    check(perf._slow_level==0,"one hitch ignored")
    perf.sample_rate(110.,120)
    check(perf._slow==0 and perf._good==0,"neutral interval resets both counts")
    for tier in range(1,4):
        perf.sample_rate(perf.limit*.77,perf.limit)
        check(perf._slow_level==tier-1,"single slow window")
        perf.sample_rate(perf.limit*.77,perf.limit)
        perf.apply(g)
        check(perf.level==tier,"two slow windows tier "+str(tier))
        check(perf._settle>=3. and perf._recover>=20.,"settling and hysteresis")
        check(perf.reason=="Время кадра","FPS reason")
    for i in 10:perf.sample_rate(5.,30)
    check(perf._slow_level==3,"hard floor")
    for i in 10:perf.sample_rate(30.,30)
    check(perf._slow_level==3,"no premature recovery")
    for tier in [2,1,0]:
        perf._recover=0.
        perf.sample_rate(perf.limit*.88,perf.limit)
        for i in 7:perf.sample_rate(perf.limit,perf.limit)
        check(perf._slow_level==tier+1,"seven good windows insufficient")
        perf.sample_rate(perf.limit,perf.limit)
        perf.apply(g)
        check(perf.level==tier,"recover one step "+str(tier))
    perf._slow_level=3
    g.adaptive=false
    perf.apply(g)
    check(perf.level==0 and perf.grade==3 and perf.limit==120,"manual quality bypasses frame adaptation")
    perf.reset_adaptive()
    check(perf._slow_level==0 and perf._elapsed==0. and perf._settle==3.,"reset preset")
    perf=Governor.new()
    perf.apply(g)
    for scene in ["menu","taxi","end"]:
        g.phase=scene
        for i in 60:perf.poll(g,.02)
    g.phase="flight"
    g.starting=true
    for i in 120:perf.poll(g,.02)
    g.starting=false
    g.paused=true
    for i in 120:perf.poll(g,.02)
    check(perf.history.is_empty(),"menu, taxi, results, start and pause excluded")
    g.paused=false
    g.phase="runway"
    for i in 32:perf.poll(g,1./64.)
    check(perf.history.size()==1 and is_equal_approx(perf.mean,64.),"runway sampling")
    check(perf.history[0].is_equal_approx(Vector2(64.,15.625)),"milliseconds per frame")
    g.phase="flight"
    for i in 16*60:perf.poll(g,1./32.)
    check(perf.history.size()==60 and perf.history[0].is_equal_approx(Vector2(32.,31.25)),"rolling 60 samples")
    print("[Governor] frame adaptation, recovery thresholds, HUD sample retention")

func _display_sampler():
    var g:=Stub.new()
    var gov:=Governor.new()
    gov.apply(g)
    gov.reset_window()
    for i in 96:gov.poll(g,1./32.)
    check(gov.level==0 and gov._slow==0,"settling")
    for i in 65:gov.poll(g,1./32.)
    check(gov.level==0,"first slow interval")
    for i in 65:gov.poll(g,1./32.)
    if DisplayServer.get_name()=="headless":
        check(gov.level==0,"headless FPS guard")
    else:
        check(gov.level==1 and gov.limit==60,"integrated display sampling")
        for i in 64*30:gov.poll(g,1./64.)
        check(gov.level==0 and gov.limit==120,"integrated display recovery")
    print("[Governor] display sampler driver=",DisplayServer.get_name()," with deterministic dt")

func _modes():
    var g:=Stub.new()
    var perf:=Governor.new()
    g.surface=SubViewport.new()
    root.add_child(g.surface)
    for limit in [30,45,60,90,120]:
        perf.limit=limit
        g.phase="menu"
        perf.sync(g)
        check(Engine.max_fps==30,"menu 30")
        for phase in ["taxi","runway","flight"]:
            g.phase=phase
            perf.sync(g)
            check(Engine.max_fps==limit and g._rate==limit,"active "+phase)
            check(g.surface.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"render "+phase)
        for phase in ["flight","end"]:
            g.phase=phase
            g.paused=phase=="flight"
            g.live_preview=false
            perf.sync(g)
            check(Engine.max_fps==20 and g.surface.render_target_update_mode==SubViewport.UPDATE_ONCE,"static "+phase)
            g.live_preview=true
            perf.sync(g)
            check(Engine.max_fps==mini(60,limit) and g.surface.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"photo "+phase)
            perf.focus(g,false)
            check(Engine.max_fps==10 and g.surface.render_target_update_mode==SubViewport.UPDATE_ONCE,"background "+phase)
            perf.focus(g,true)
            check(Engine.max_fps==mini(60,limit) and perf._settle==3.,"return "+phase)
        g.live_preview=false
        g.paused=false
    g.surface.free()
    print("[Governor] menu, 3D viewport redraw, pause, results, preview and background modes")

func _game():
    # Keep any existing test profile byte-for-byte, even if check.sh shares it.
    var had_file:=FileAccess.file_exists(PREFS)
    var original:=FileAccess.get_file_as_bytes(PREFS) if had_file else PackedByteArray()
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.set_process(false)
    var governor=g.performance
    g.adaptive=true
    g.thermal_guard=true
    g.screen._click("advanced")
    await process_frame
    await process_frame
    if not g.screen.advanced and DisplayServer.get_name()=="headless":
        # The headless renderer can skip _draw(), where the dialog is lazy-loaded.
        g.screen.advanced=load("res://lobby/advanced.gd").new()
    for i in Governor.PROFILES.size():
        var p:Array=Governor.PROFILES[i]
        g.screen._click("adv_preset"+str(i))
        check(g.quality==p[1] and g.fps_cap==p[2],"preset "+p[0])
        check(g.shadow_detail==-1 and g.foliage_detail==-1 and g.view_detail==-1 and g.detail_clouds==-1,"preset auto")
        check(Engine.max_fps==30,"preset in menu")
        var stage:SubViewport=g.screen.stage
        check(stage.size==[Vector2i(864,368),Vector2i(1296,552),Vector2i(1728,736),Vector2i(1728,736)][g.quality],"hangar size")
        check(stage.msaa_3d==(Viewport.MSAA_DISABLED if g.quality==0 else Viewport.MSAA_2X),"hangar smoothing")
    g.screen.panel="hangar"
    g.screen._process(.01)
    var vp:SubViewport=g.screen.stage
    check(vp.render_target_update_mode==SubViewport.UPDATE_ONCE,"request first hangar frame")
    # Emulate end of frame in headless mode, where UPDATE_ONCE is not consumed.
    vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
    g.screen._process(.01)
    check(vp.render_target_update_mode==SubViewport.UPDATE_DISABLED,"skip redundant idle frame")
    g.screen._process(.05)
    check(vp.render_target_update_mode==SubViewport.UPDATE_ONCE,"idle orbit advances")
    vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
    g.screen.drag=1
    var prev_angle:Vector3=g.screen.orbit.position
    g.screen.yaw+=.15
    g.screen._process(.005)
    check(vp.render_target_update_mode==SubViewport.UPDATE_ONCE and prev_angle.distance_to(g.screen.orbit.position)>1.,"drag refreshes immediately")
    g.screen.drag=-10
    vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
    g.screen.panel="settings"
    g.screen._process(.1)
    check(vp.render_target_update_mode==SubViewport.UPDATE_DISABLED,"freeze hangar behind settings")
    g.free_flight=true
    g.slalom=false
    g.range_mode=false
    g.mission=-1
    g.region=0
    g.practice_start=1
    g.quality=1
    g.fps_cap=120
    g.show_chart=true
    g.launch()
    for i in 4:await process_frame
    check(g.phase=="flight" and Engine.max_fps==120,"game launch")
    if g.phase=="flight":
        var sun:DirectionalLight3D=g.world.get_node("Sun")
        var tile:MeshInstance3D=g.ground_map.get_node("Tile_00_00")
        var forest:MultiMeshInstance3D=g.world.get_node("Forest").get_child(0,true)
        g.quality=3
        for i in 4:
            governor.thermal=[0,2,3,4][i]
            g.apply_options()
            var q:=3-i
            check(g.surface.size==governor.target(g),"resized game viewport")
            check(sun.shadow_enabled==(q>0),"directional shadows")
            check(is_equal_approx(sun.directional_shadow_max_distance,maxf(50.,Governor.RANGE[q])),"shadow range")
            check(is_equal_approx(g.surface.mesh_lod_threshold,[3.5,2.,1.35,1.05][q]),"mesh LOD gate")
            check(is_equal_approx(forest.visibility_range_end,[2700.,4500.,6600.,8500.][q]),"tree range")
            check(is_equal_approx(tile.lod_bias,[.6,.85,1.,1.3][q]),"terrain LOD")
            check(is_equal_approx(tile.visibility_range_end,0. if q>=2 else Governor.DISTANCE[q]+12500.),"terrain horizon")
            for side in 4:
                check(g.ground_map.get_node("Horizon_%d"%side).visible==(q>=2),"skyline follows terrain distance")
            check(is_equal_approx(g.camera.far,maxf(40000.,Governor.DISTANCE[q]*3.)),"camera far")
        g.save_state()
        var saved:=ConfigFile.new()
        check(saved.load(PREFS)==OK and saved.get_value("pilot","quality")==3 and saved.get_value("pilot","fps_cap")==120,"temporary pressure does not overwrite pilot settings")
        governor.thermal=0
        governor._thermal_hold=0.
        g.shadow_detail=0
        g.view_detail=0
        g.foliage_detail=3
        g.apply_options()
        check(not sun.shadow_enabled and is_equal_approx(forest.visibility_range_end,6600.),"manual detail capped by view range")
        check(not g.ground_map.get_node("Horizon_0").visible,"manual short range cuts the far ridge")
        g.view_detail=3
        g.apply_options()
        check(g.ground_map.get_node("Horizon_0").visible,"distant ridge restored with terrain")
        g.view_detail=0
        g.apply_options()
        g.action("chart")
        check(g.paused and g.map_visible and g._rate==20,"map freeze")
        g.resume()
        check(not g.paused and g._rate==120 and governor._settle==3.,"resume from map")
        g.action("pause")
        check(g.paused and g._rate==20,"pause")
        g.activate_preview(true)
        check(g._rate==60 and g.surface.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"photo or replay")
        g.activate_preview(false)
        check(g._rate==20 and g.surface.render_target_update_mode==SubViewport.UPDATE_ONCE,"return from preview")
        g.resume()
        g._notification(MainLoop.NOTIFICATION_OS_MEMORY_WARNING)
        check(governor.low_memory and governor.level==3 and Engine.max_fps==30,"OS memory warning")
        g.to_menu()
        check(g.phase=="menu" and Engine.max_fps==30,"return to menu")
    g.free()
    await process_frame
    await process_frame
    await process_frame
    if had_file:
        var restored:=FileAccess.open(PREFS,FileAccess.WRITE)
        restored.store_buffer(original)
        restored.close()
    elif FileAccess.file_exists(PREFS):DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
    print("[Governor] real menu, hangar, presets, flight world, chart, preview and profile persistence")

func _test():
    _limits()
    _pressure()
    _sample()
    _display_sampler()
    _modes()
    if not OS.get_cmdline_user_args().has("--poll-only"):await _game()
    Engine.max_fps=initial_cap
    print("[Governor] checks=",checks," errors=",failures)
    # Let the dummy mixer drain the final queued audio block before quit.
    await create_timer(.18,true,false,true).timeout
    quit(1 if failures>0 else 0)
