extends SceneTree
# godot --headless --script res://verification/traffic_test.gd -- 20261214
# Same seed gives the same flight paths on repeated runs. No render loop needed.
const COUNT := 20
const HZ := 60
const SECONDS := 240
const BASE := Vector3(0,0,1380)
var errors := 0
var max_base := 0
var min_cells := 16
var min_span := Vector2(60000,60000)

func _initialize():
    call_deferred("_test")

func _mock(_kind: int) -> Node3D:
    return Node3D.new()

func _check(ok: bool, label: String):
    if not ok:
        errors+=1
        if errors<8: push_error(label)

func _distribution(t: Node, sec: int):
    var quad := [0,0,0,0]
    var occupied := {}
    var limits_min := Vector2(INF, INF)
    var limits_max := Vector2(-INF, -INF)
    var near_base := 0
    var types := {}
    for bot in t.bots:
        var p := Vector2(bot.position.x,bot.position.z)
        quad[int(p.x>=0)+2*int(p.y>=0)]+=1
        occupied[Vector2i((p+Vector2.ONE*30000.)/15000.)] = true
        limits_min = limits_min.min(p)
        limits_max = limits_max.max(p)
        types[bot.get_meta("kind")] = true
        if p.distance_to(Vector2(BASE.x,BASE.z))<3000.: near_base+=1
    var span := limits_max-limits_min
    max_base = maxi(max_base,near_base)
    min_cells = mini(min_cells,occupied.size())
    min_span = min_span.min(span)
    _check(types.size()==3,"Missing type")
    _check(quad.min()>=2,"Empty or underpopulated quadrant at %d seconds"%sec)
    _check(occupied.size()>=12,"Aircraft too concentrated at %d seconds"%sec)
    _check(minf(span.x,span.y)>36000.,"Narrow distribution at %d seconds"%sec)
    if sec==0:
        _check(occupied.size()==16,"Every sector must have an initial aircraft")
        _check(minf(span.x,span.y)>=56400.,"Initial flights don't reach all four edges")
    if sec==0 or sec==SECONDS:
        print("t=",sec," quadrants=",quad," occupied=",occupied.size(),"/16 spread_m=",span," within_3km_base=",near_base)

func _independence(t: Node, land: Node, run_seed: int):
    # The same seed must lead to the same trajectories even with a different
    # spectator. Keep both observers above the aircraft to avoid triggering
    # legitimate short-range separation.
    var other=preload("res://flight/traffic.gd").new()
    root.add_child(other)
    other.setup(land,_mock,run_seed)
    var max_drift:=0.
    for i in HZ*30:
        t.tick(1./HZ,Vector3(0,10000,1380),Vector3.ZERO)
        other.tick(1./HZ,Vector3(-13000.+i*4.,10000,11000),Vector3(240,0,0))
        if i%HZ==0:
            for j in COUNT:
                var a: Vector3=t.bots[j].position
                max_drift=maxf(max_drift,a.distance_to(other.bots[j].position))
    _check(max_drift<.001,"Traffic followed the observer")
    print("Independence test max_drift_m=",max_drift)
    other.free()

func _test():
    var args := OS.get_cmdline_user_args()
    var seed_value := int(args[0]) if args.size() else 20261214
    var land=preload("res://terrain/terrain.gd").new()
    root.add_child(land)
    var t=preload("res://flight/traffic.gd").new()
    root.add_child(t)
    t.setup(land,_mock,seed_value)
    _check(t.bots.size()==COUNT,"Count")
    _independence(t,land,seed_value)
    t.setup(land,_mock,seed_value)
    _distribution(t,0)
    var extreme:=0.
    var minheight:=INF
    var contacts:=0
    var closest:=INF
    var closest_player:=INF
    var prev:=BASE
    var start:=Time.get_ticks_msec()
    for i in range(HZ*SECONDS):
        var x:=i/float(HZ)
        var pos:=BASE
        if x>60.:
            # Traverse a wide winding path, including all quadrants, inside the map.
            var u:=(x-60)*.025
            pos=Vector3(10300.*sin(u),clampf((x-60)*82,0.,3000.),1380.+11200.*sin(u*1.6))
        var v:=(pos-prev)*HZ
        prev=pos
        if i==7000: t.respawn(0)
        if i==9900: t.respawn(18)
        t.tick(1./HZ,pos,v)
        var nearest:=INF
        for a in range(COUNT):
            var p: Vector3=t.bots[a].position
            minheight=minf(minheight,p.y-land.ground_height(p.x,p.z))
            nearest=minf(nearest,p.distance_to(pos))
            extreme=maxf(extreme,maxf(absf(p.x),absf(p.z)))
            if i%4==0:
                for k in range(a):
                    closest=minf(closest,p.distance_to(t.bots[k].position))
        closest_player=minf(closest_player,nearest)
        if nearest<3000.: contacts+=1
        if (i+1)%HZ==0: _distribution(t,int((i+1)/float(HZ)))
    _check(extreme<30000.,"Map boundary")
    _check(minheight>=144.,"Terrain clearance")
    _check(closest>=30.,"Separation between aircraft")
    _check(closest_player>=30.,"Player separation")
    _check(max_base<=5,"Crowded runway")
    _check(t.bots.size()==COUNT,"Respawn changed count")
    print("Traffic test seed=",seed_value," duration_s=",SECONDS," elapsed_ms=",Time.get_ticks_msec()-start," extent_m=",extreme," minimum_AGL_m=",minheight," min_cells=",min_cells," min_span_m=",min_span," max_near_base=",max_base," contact_frames=",contacts," closest_bots_m=",closest," closest_player_m=",closest_player," errors=",errors)
    quit(int(errors>0))
