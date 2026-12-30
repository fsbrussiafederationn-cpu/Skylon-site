extends "res://verification/avionics_test.gd"
## Owns a disposable profile. Exercise real board and round dispatch instead
## of independently reimplementing selection, scoring or inventory rules.
const Stores=preload("res://systems/air_stores.gd")
const Plan=preload("res://sortie/plan.gd")
const Trail=preload("res://flight/exhaust.gd")
const DT:=1./60.
var ring
var mark:Node3D
var origin:=Vector3.ZERO

func catalogue():
    var seen:={}
    var cfg:=Plan.new()
    cfg.restore({})
    for group in Stores.FAMILIES:
        check(Stores.FAMILIES[group].size()==Stores.TIER[group].size(),"tier count "+str(group))
        for i in Stores.FAMILIES[group].size():
            var key:int=group*100+i+1
            var id:=3 if Stores.allowed(3,key) else 1
            var entry:=Stores.title(key)
            check(not seen.has(entry) and not entry.is_empty(),"unique name "+entry)
            seen[entry]=true
            check(Stores.allowed(0,key)!=Stores.allowed(4,key) and not Stores.allowed(10,key),"rack type "+entry)
            check(Stores.grade(key) in range(5) and Stores.haze(key)>0.,"effect "+entry)
            check(Stores.reach(key)>0. or Stores.mode(key)>=Stores.MANUAL,"range "+entry)
            cfg.preset(id,1).round_id=key
            check(cfg.preset(id,1).round_id==key and cfg.preset(id,0).round_id==0,"slot "+entry)
    check(seen.size()==80,"24 air groups plus seven helicopter rockets")
    for invalid in [3408,3101,3400,2000,-1,"902",999999999]:
        cfg.preset(0).round_id=invalid
        check(cfg.preset(0).round_id==0,"invalid item "+str(invalid))
    cfg.restore({"presets":{"1/0":{"seek":2,"hardpoints":3,"fab":2}}})
    var old:=cfg.preset(1)
    check(old.round_id==0 and old.fab==2 and old.hardpoints==3,"old settings preserved")
    check(Stores.resolve(1,old,4)==301 and Stores.resolve(1,old,3)==2,"alternating legacy")
    check(Stores.haze(401)<Stores.haze(902)*.3,"low-smoke profile")
    check(Stores.grade(2)>Stores.grade(1) and Stores.grade(102)>Stores.grade(101),"extended variants")
    check(Stores.mode(702)==Stores.IR and Stores.mode(1102)==Stores.SEMI,"early suffixes")
    check(Stores.mode(1701)==Stores.ACTIVE and Stores.mode(2007)==Stores.IR,"MICA families")

func browse():
    var b=g.screen.board16
    var names:={}
    for id in [1,3]:
        g.select_vehicle(id)
        g.screen._click("ops")
        g.screen._click("seek")
        var picker=b.rack_view
        check(picker.visible,"open picker "+str(id))
        for tab in range(1,3 if id==3 else 5):
            g.screen._click("filter_"+str(tab))
            for key in picker._list:
                check(Stores.allowed(id,key) and not names.has(key),"section "+str(key))
                names[key]=true
                check(picker._hints(key).size()==2,"hint "+str(key))
        g.screen._click("ops_back")
        check(not picker.visible and b.config.round_id==0,"cancel does not install")
        g.screen._click("seek")
        g.screen._click("filter_1")
        var key:=3407 if id==3 else 401
        if id==1:
            var pos:int=picker._list.find(key)
            for i in pos/picker.PAGE:g.screen._click("newer")
        g.screen._click("round_"+str(key))
        g.screen._click("apply")
        check(not picker.visible and g.sortie.preset(id).round_id==key,"confirmed selection")
        g.screen._click("ops_done")
    check(names.size()==80,"all items reachable")
    var cfg=Plan.new()
    cfg.restore(g.sortie.data.duplicate(true))
    check(cfg.preset(1).round_id==401 and cfg.preset(3).round_id==3407,"independent racks")

func _stage(key:int,d:=540.,yaw:=0.):
    origin=p.position
    p.basis=Basis.IDENTITY
    g.alert_time=600.
    g.warning=0.
    g.phase="flight"
    g.tag_target=-1
    g.tag_cd=0.
    g.missed=false
    g.sparks.sweep=0.
    g.sparks.clip.active=false
    g.sparks.token.hide()
    g.sparks.miss()
    if g.craft.wing:g.craft.wing.reset()
    ring=g.focus_ring
    ring.flash=0.
    ring.select(g.traffic,-1)
    ring.rest.fill(360.)
    q.cfg.round_id=key
    q.cfg.radar=0
    q.cfg.visor=0
    q.health._jammed=false
    for a in g.traffic.bots:a.visible=false
    mark=g.traffic.bots[0]
    g.traffic._pilots[0].down=-1.
    mark.set_meta("round_hp",3)
    mark.set_meta("team",1)
    mark.visible=true
    mark.position=origin+Vector3.FORWARD*d
    mark.basis=Basis(Vector3.UP,yaw)

func step_round(count:int):
    for i in count:
        g._closest()
        g._round(DT)

func locked(key:int,d:=540.):
    _stage(key,d)
    step_round(89)
    check(not ring.ready,"delay "+str(key))
    step_round(1)
    check(ring.ready,"lock "+str(key))
    g.action("tag")
    check(g.tag_target==0 and g.sparks.clip.round_id==key,"snapshot "+str(key))

func launch_cases():
    var n:int=g.score
    _stage(902)
    var shot=preload("res://flight/score_clip.gd").new()
    shot.begin(p,mark,Vector3.ZERO,902)
    var edge:float=shot.start_rate*DT*.5
    shot.point=mark.position+Vector3.BACK*(g.Rules.CLIP_TOUCH+edge)
    shot.advance(DT,mark)
    check(shot.complete,"fast pass enters the scoring zone during the tick")
    shot.begin(p,mark,Vector3.ZERO,902)
    shot.point=mark.position+Vector3.RIGHT*(g.Rules.CLIP_TOUCH+3.)
    shot.advance(DT,mark)
    check(not shot.complete,"passing outside the zone gives no point")
    locked(902)
    p.rotate_y(PI)
    step_round(6)
    check(not ring.ready and g.tag_target==0 and ring.autonomous,"IR independent of carrier")
    step_round(220)
    check(g.score==n+1,"one point on autonomous arrival")
    locked(605)
    p.rotate_y(PI)
    step_round(1)
    check(g.tag_target==-1 and g.sparks.lost,"Sparrow needs illumination")
    locked(2)
    p.rotate_y(PI)
    step_round(18)
    check(g.tag_target==0 and g.sparks.clip.coasting,"brief interruption")
    p.basis=Basis.IDENTITY
    step_round(1)
    check(g.tag_target==0 and not g.sparks.clip.coasting,"reacquire original track")
    p.rotate_y(PI)
    step_round(48)
    check(g.tag_target<0,"memory expires")
    locked(503,1800.)
    check(not ring.autonomous,"long active launch starts with link")
    step_round(145)
    check(ring.autonomous and g.tag_target==0,"own radar takes over")
    p.rotate_y(PI)
    step_round(55)
    check(g.tag_target==0 and not g.sparks.clip.coasting,"no further update needed")
    locked(202,2400.)
    p.rotate_y(PI)
    step_round(50)
    check(g.tag_target<0,"lost before active handover")
    for key in [1801,1901]:
        locked(key,1800.)
        check(not ring.autonomous,"delayed heat")
        step_round(148)
        check(ring.autonomous and ring.channel().begins_with("ИК"),"heat handover, not radar")
    locked(401,700.)
    ring._reply=.05
    step_round(6)
    check(g.sparks.clip.coasting and ring.flash>0. and g.tag_target==0,"9M flash pause")
    step_round(24)
    check(not g.sparks.clip.coasting and g.tag_target==0,"9M resumes")
    mark.set_meta("life",int(mark.get_meta("life",0))+1)
    step_round(1)
    check(g.tag_target<0,"no point on recycled slot")
    _stage(701,620.,PI)
    step_round(100)
    check(not ring.ready and ring.count==0,"early IR rejects front")
    mark.basis=Basis.IDENTITY
    step_round(90)
    check(ring.ready,"early IR accepts rear")
    _stage(1101)
    q.health._jammed=true
    step_round(100)
    check(not ring.ready,"radar fault")
    for key in [2101,2201]:
        _stage(key)
        step_round(100)
        check(not ring.ready and ring.count==0,"no false lock")
        g.action("tag")
        if key==2101:
            g.hud.round_drag=Vector2(.6,-.6)
            step_round(4)
            var face:Vector3=g.sparks.clip.facing
            check(face.x>0. and face.y>0.,"two-axis correction")
            g.hud.round_drag=Vector2.ZERO
        else:
            p.rotate_y(-.15)
            step_round(9)
            check(g.sparks.clip.in_beam and g.sparks.clip.facing.x>.05,"beam movement")
            p.rotate_y(PI)
            step_round(1)
            check(not g.sparks.clip.in_beam,"beam disconnect")
    _stage(902)
    g.action("tag")
    p.rotate_y(1.)
    step_round(60)
    check(g.sparks.clip.facing==Vector3.FORWARD and g.tag_target==-1,"unlocked flies straight")

func rotor_cases():
    g.to_menu()
    await process_frame
    g.select_vehicle(3)
    g.free_flight=false
    g.range_mode=false
    g.mission=-1
    g.practice_start=0
    await g.launch()
    g.set_physics_process(false)
    q=g.sortie.live
    p=g.player
    g.action("skip")
    p.air_start(g.kind,Vector3(0,3200,-3500),0.)
    _stage(3407,170.)
    step_round(99)
    check(ring.count==0 and not ring.ready and q.guidance()==Stores.SALVO,"no auto-lock on Hydra")
    var view=g.comet_view
    var score:int=g.score
    view._keyboard=true
    step_round(25)
    view.toggle()
    view.toggle()
    check(view._keyboard and not view.live,"leaving follow mode preserves the held trigger")
    view._keyboard=false
    check(view.remaining==57 and view.burning,"three in one burst")
    check((view._slots[0].clip.point.x-origin.x)*(view._slots[1].clip.point.x-origin.x)<0.,"alternating sides")
    var first:Vector3=view._slots[0].clip.facing
    p.rotate_y(PI)
    step_round(6)
    check(first==view._slots[0].clip.facing,"fixed salvo direction")
    step_round(180)
    check(g.score==score+1,"salvo hits once")
    check(g.sparks.plumes.written>0 and g.sparks.plumes._live>0,"smoke still visible")
    _stage(1003,270.)
    step_round(90)
    check(ring.ready,"helicopter heat option")
    g.action("tag")
    check(g.tag_target==0 and view.remaining==56,"guided first shot uses one")
    step_round(140)
    check(g.score==score+2,"guided shot reaches contact")
    step_round(550)
    check(g.sparks.plumes._live==0 and view._batch.visible_instance_count==0,"no stale effects")

func particles():
    for low in [true,false]:
        var v:=Trail.new()
        v.setup(low,false)
        var sample:=Trail.PathSample.new()
        var cap:int=v.SMALL_POOL if low else v.MAX_PARTS
        v.trace(sample,Vector3.ZERO,1.,true)
        for f in range(1,5):
            v.advance(DT,Vector3.ZERO)
            var nozzle:=Vector3.FORWARD*(4.*f)
            v.trace(sample,nozzle,1.,true)
            var piece:=v.multimesh.get_instance_transform(0)
            check(v.written==1 and sample.slot==0,"reuse the active smoke tip")
            if DisplayServer.get_name()!="headless":
                check((piece.origin+piece.basis.x*.5).is_equal_approx(nozzle),"no gap behind the nozzle")
        var count:=v.written
        v.trace(sample,Vector3.RIGHT*5000.,1.,true)
        check(v.written==count and sample.slot<0,"no bridge across recycled token")
        sample.reset()
        for i in 3100:
            v.advance(DT,Vector3.RIGHT)
            for j in 6:
                v.trace(sample,Vector3.FORWARD*(i*4+j),1.)
                sample.started-=.08
        check(v.written>cap and v._live<=cap and v.multimesh.instance_count==cap,"fixed pool")
        v.advance(5.,Vector3.ZERO)
        check(v._live==0 and v.multimesh.visible_instance_count==0,"pool retires")
        v.free()

func run():
    catalogue()
    particles()
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.quality=1
    g.purchases=[3,4]
    browse()
    await fly(1,{},true,true)
    launch_cases()
    await rotor_cases()
    g.to_menu()
    await process_frame
    g.queue_free()
    await create_timer(.2).timeout
    print("[Air stores] ",ran," checks, ",failed," failures")
    quit(int(failed>0))
