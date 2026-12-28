extends RefCounted
## Neither adaptive measures nor screen changes overwrite the pilot's settings.
const PROFILES := [["Экономичный",0,30],["Баланс",1,60],["Плавный",1,90],["Максимум",2,120],["Кино",3,60]]
const THERMAL:=["Норма","Тёплый","Нагрев","Сильный","Критический","Предел","Выключение"]
const DISTANCE:=[6600.,10500.,16000.,23000.]
const SHADOWS:=[0,1024,1536,2048]
const RANGE:=[0.,235.,475.,675.]
const INTERVAL:=2.
var level:=0
var thermal:=-1
var power_save:=false
var limit:=60
var scale:=1.
var low_memory:=false
var history:=PackedVector2Array()
var _power
var _battery_service
var _charging:=false
var _hold:=0.
var _recover:=0.
var _poll:=0.
var _frames:=0
var _elapsed:=0.
var _slow:=0
var _good:=0
var _settle:=0.
var _sample:=0.
var _sample_frames:=0
var _applied_flag:=-1
var _active:=true
var _pause_mode:=-1
var mean:=0.
var reason:=""
var battery:=-1
var _slow_level:=0
var _emergency:=0.
var _thermal_hold:=0.
var last_width:=0
var grade:=1
var shadow:=1

func connect_android():
    if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):return
    var runtime=Engine.get_singleton("AndroidRuntime")
    if runtime==null:return
    var activity=runtime.getActivity()
    if activity!=null:
        _power=activity.getSystemService("power")
        _battery_service=activity.getSystemService("batterymanager")
    _read()

func _read():
    if _battery_service!=null:
        battery=_battery_service.getIntProperty(4)
        _charging=_battery_service.isCharging()
    if _power!=null:
        power_save=_power.isPowerSaveMode()
        if OS.get_version().get_slice(".",0).to_int()>=10:
            thermal=clampi(_power.getCurrentThermalStatus(),-1,6)

func trim_memory():
    low_memory=true
    _emergency=90.

func reset_window():
    _slow=0
    _good=0
    _elapsed=0.
    _frames=0
    _settle=3.

func reset_adaptive():
    _slow_level=0
    reset_window()

func apply(g):
    var load_level:=_slow_level if g.adaptive else 0
    var protect:=0
    var weak_battery:=battery>=0 and battery<=12 and not _charging
    if g.thermal_guard:
        if thermal>=4: protect=3
        elif thermal>=3: protect=2
        elif thermal>=2: protect=1
        if power_save:protect=maxi(2,protect)
        if weak_battery:protect=maxi(2,protect)
    # Keep a hard floor for severe pressure, even with adaptation disabled.
    if thermal>=4 or low_memory:protect=3
    if protect>0:
        _thermal_hold=30.
        _hold=protect
    elif _thermal_hold>0. and g.thermal_guard:protect=int(_hold)
    level=maxi(load_level,protect)
    reason=""
    if level>0:
        if low_memory:reason="Память"
        elif load_level>protect:reason="Время кадра"
        elif thermal>=3:reason="Охлаждение"
        elif power_save:reason="Экономия заряда"
        elif weak_battery:reason="Мало заряда"
        else:reason="Охлаждение"
    limit=mini(g.fps_cap,[120,60,45,30][level])
    grade=mini(g.quality,[3,2,1,0][level])
    scale=[1.,.90,.80,.72][level]
    if not g.adaptive and level<3:scale=1.
    shadow=clampi((grade if g.shadow_detail<0 else int(g.shadow_detail)),0,[3,2,1,0][level])
    g.effective_quality=grade

func target(g)->Vector2i:
    var native:Vector2i=g.Graphics.dimensions(grade,g.get_window().size)
    var factor:=minf(1.,maxf(scale,480./maxf(1,native.y)))
    if factor==1.:return native
    return Vector2i(maxi(2,roundi(native.x*factor*.5)*2),maxi(2,roundi(native.y*factor*.5)*2))

func sample_rate(fps:float,target_cap:int):
    # A single hitch cannot trigger a quality switch. Recover one step at a time.
    if fps<target_cap*.79:
        _slow+=1
        _good=0
    elif fps>=target_cap*.94:
        _good+=1
        _slow=0
    else:
        _good=0
        _slow=0
    if _slow>=2 and _slow_level<3:
        _slow_level+=1
        _recover=20.+_slow_level*6.
        reset_window()
    elif _good>=8 and _slow_level>0 and _recover<=0:
        _slow_level-=1
        _recover=30.
        reset_window()

func poll(g,dt:float):
    _poll-=dt
    _thermal_hold=maxf(0.,_thermal_hold-dt)
    _recover=maxf(0.,_recover-dt)
    _emergency-=dt
    var prev:=level
    var changed:=false
    if _poll<=0.:
        _poll=3.
        _read()
        if _emergency<=0.:low_memory=false
        changed=true
    if g.phase=="flight" or g.phase=="runway":
        if not g.paused and not g.starting:
            _settle-=dt
            _sample+=dt
            _sample_frames+=1
            if _sample>=.5:
                mean=_sample_frames/_sample
                history.append(Vector2(mean,1000./maxf(1,mean)))
                if history.size()>60:history.remove_at(0)
                _sample=0.
                _sample_frames=0
            if g.adaptive and _settle<=0. and not DisplayServer.get_name()=="headless":
                _elapsed+=dt
                _frames+=1
                if _elapsed>=INTERVAL:
                    sample_rate(_frames/_elapsed,limit)
                    _frames=0
                    _elapsed=0.
                    changed=true
    if changed:
        apply(g)
        if prev!=level:
            g.apply_options()
            if g.phase=="flight" and not g.paused:
                g._say(("Графика восстановлена" if level==0 else reason+"   /   до %d FPS"%limit))
            print("[Cooling] tier=",level," thermal=",thermal," memory=",low_memory," reason=",reason)
    sync(g)

func sync(g,force:=false):
    # Freeze the 3D viewport in pause/map/results. The photo and replay tools
    # explicitly re-enable it. A static surface receives one final frame.
    var mode:=0
    if not _active:mode=4
    elif g.phase=="menu":mode=1
    elif g.paused or g.phase=="end":
        mode=3 if g.live_preview else 2
    var cap:int=[limit,mini(limit,30),20,mini(limit,60),10][mode]
    if g.get("up")!=null and g.up.has("mobile") and mode in [1,3]:
        var wanted:int=g.up.mobile.prefs.get("hangar" if mode==1 else "replay",30 if mode==1 else 60)
        cap=mini(wanted,[120,60,45,30][level])
    if force or g._rate!=cap:
        g._rate=cap
        g.Graphics.apply_rate(cap)
    if is_instance_valid(g.surface) and (_pause_mode!=mode or force):
        g.surface.render_target_update_mode=SubViewport.UPDATE_ONCE if mode in [2,4] else SubViewport.UPDATE_ALWAYS
    _pause_mode=mode

func focus(g,active:bool):
    _active=active
    _poll=0.
    reset_window()
    sync(g,true)

# The older Android emulator driver counts the entire directional shadow
# block against its fragment uniform budget. Never downgrade hardware GPUs.
static func can_shadow()->bool:
    return not RenderingServer.get_video_adapter_name().to_lower().contains("swiftshader")

func apply_world(g):
    if not is_instance_valid(g.surface) or not is_instance_valid(g.world):return
    var sun=g.world.get_node("Sun")
    sun.shadow_enabled=shadow>0 and can_shadow()
    sun.directional_shadow_max_distance=maxf(50.,RANGE[shadow])
    if sun.shadow_enabled: RenderingServer.directional_shadow_atlas_set_size(SHADOWS[shadow],true)
    g.surface.mesh_lod_threshold=[3.5,2.,1.35,1.05][grade]
    var draw_level:int=mini(g.view_detail if g.view_detail>=0 else grade,3-level)
    var reach:float=DISTANCE[draw_level]
    var forest=g.world.get_node_or_null("Forest")
    if forest!=null:
        var foliage:int=mini(g.foliage_detail if g.foliage_detail>=0 else grade,3-level)
        for batch in forest.get_children(true):
            if batch is MultiMeshInstance3D:
                batch.visibility_range_end=minf(reach,[2700.,4500.,6600.,8500.][foliage])
                batch.visibility_range_end_margin=160.
    var terrain=g.world.get_node_or_null("Terrain")
    if terrain!=null:
        for tile in terrain.get_children(true):
            if not tile is MeshInstance3D:continue
            if tile.get_aabb().size.x<=3000.:
                tile.lod_bias=[.6,.85,1.,1.3][draw_level]
                # Always retain terrain far beyond the flight path.
                tile.visibility_range_end=0. if draw_level>=2 else reach+12500.
                tile.visibility_range_end_margin=800.
            elif tile.name.begins_with("Horizon_"):
                # The four off-map ridges are open along the survey edge.
                # Their base is missing when distant terrain tiles are culled.
                tile.visible=draw_level>=2
    if is_instance_valid(g.camera):g.camera.far=maxf(40000.,reach*3.)
