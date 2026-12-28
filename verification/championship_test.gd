extends SceneTree
# Isolated test data only. Exercises real menu launches, cup scoring,
# group commands, playback and serialization with programmatic test positions.
const Library=preload("res://traffic/library.gd")
const Cup=preload("res://traffic/championship.gd")
var g
var r
var checks:=0
var bad:=0

func _initialize():call_deferred("_begin")

func test(ok:bool,what:String):
    checks+=1
    if not ok:
        bad+=1
        push_error(what)

func _launch(mode:String):
    g.plus.active="races"
    g.plus.present()
    r.choose(mode,1)
    for i in 12:
        await process_frame
        if not g.starting:break
    test(g.phase=="flight","launch "+mode)

func _race(index:int):
    g.kind=index%3
    r.prefs.format=index%2
    await _launch("season")
    var trial=g.trial
    var c=r.race
    test(c.event==1+index%2,"format")
    test(c.rivals.size()==4 and c.competitors.size()==4,"four opponents")
    test(c.delay>0. and trial.passed==0,"countdown")
    if index==1:g.throttle=.6
    for i in 182:r.hold(1./60.)
    test(c.penalty==(2. if index==1 else 0.),"false start")
    var gap:=INF
    var delta_sum:=0.
    var n:=0
    var source=c.rivals[0]
    var best_time:float=c.rivals[-1].times[trial.total]
    # Simulate one path through the field including close passes.
    var t:=0.
    var previous:Vector3=g.player.position
    var finish:float=best_time-.2
    var t_stop:float=c.rivals[0].times[trial.total]+.1
    while t<t_stop:
        t+=.1
        if t<finish:
            var point:Vector3=c.rivals[-1].sample(t+.23)
            g.player.position=point
            g.player.velocity=(point-previous)/.1
            previous=point
            trial.tick(.1,g.player)
            if trial.done:break
        elif not trial.done:
            for k in range(trial.passed,trial.total):
                g.player.position=trial.centers[k]-trial.normals[k]*35.
                trial.tick(.1,g.player)
                g.player.position=trial.centers[k]+trial.normals[k]*35.
                trial.tick(.1,g.player)
            break
        c.tick(.1)
        g.recorder.tick(g,.1)
        for i in c.rivals.size():
            var bot:Node3D=c.rivals[i].node
            for j in i:gap=minf(gap,bot.position.distance_to(c.rivals[j].node.position))
            gap=minf(gap,bot.position.distance_to(g.player.position))
            if not bot.transform.is_finite():bad+=1
            delta_sum+=c.rivals[i].drift.length()
            n+=1
    test(n>200 and gap>17.9 and delta_sum>0.,"separation and dynamic line %.2f"%gap)
    test(trial.done,"finish")
    test(c.rivals[2].slips.any(func(m):return m!=0.),"risk and recovery")
    g._finish("Test",true)
    test(r.prefs.round==index+1,"next championship round")
    test(r.prefs.table[4].size()==trial.total and r.prefs.results.size()==5,"persist splits")
    test(r.prefs.table[2].back()>0.,"timings")
    test(r.prefs.points.reduce(func(a,b):return a+b,0)==33*(index+1),"standings")
    await process_frame
    if g.screen.editor:
        var cut=g.screen.editor
        test(cut._photo_note!="" and g.camera.transform.is_finite(),"photo finish")
        cut.back()
        await process_frame
    else:
        c._photo_finish(.3)
        test(is_instance_valid(g.screen.editor),"fallback replay cut")
        if g.screen.editor:g.screen.editor.back()
    test(not Library.best(g.course,g.kind,g.course_times()[g.kind]).is_empty(),"stored record")
    g.to_menu()
    await process_frame

func _display():
    await _launch("team")
    test(g.formation.members.size()==4,"team launched")
    var team=r.team
    test(team.lead==0,"leader selected")
    for step in 720:_advance()
    test(team.score>0. and team._tails[0].size()>5,"synchrony and smoke")
    team._wheel=true
    await process_frame
    test(team._switch.has_area(),"visible team switch")
    team._wheel=false
    team.execute(1)
    test(team.lead==-1,"handover")
    team.execute(4)
    for step in 360:_advance()
    test(team.shape==1 and team._transition==0.,"morph complete")
    team.execute(0)
    test(team.opened,"separation")
    for step in 400:_advance()
    team.execute(0)
    for step in 400:_advance()
    team.execute(2)
    for step in 196:_advance()
    test(team._pitch_time>0.,"counted loop")
    for step in 424:_advance()
    test(team.course.y.y<-.9 and team.travel.normalized().z<0.,"inverted at apex")
    for step in 430:_advance()
    test(team._pitch_time<0.,"loop done")
    g.player.position=Vector3(0,800.,-1300.)
    team.execute(3)
    for step in 550:
        if g.paused:break
        _advance()
    test(g.paused and is_instance_valid(g.screen.editor),"fan finish show")
    var viewer=g.screen.editor
    test(viewer._auto_reel and viewer._cuts.size()==4,"highlight reel")
    test(g.recorder.now-team._best_time<=21.,"recent synchrony mark")
    viewer.playing=false
    viewer.seek(2.)
    viewer._act("edit")
    viewer._act("trimA")
    viewer.seek(5.)
    viewer._act("mark")
    viewer._mark("Проверка")
    viewer._act("actor")
    viewer._act("cut")
    viewer._act("inputs")
    viewer.seek(11.)
    viewer._act("trimB")
    test(viewer._show_input and viewer._focus>=0,"control display and bot view")
    var clip:String=viewer.save_clip()
    test(clip!="","saved clip")
    var info:=Library.read_clip(clip)
    test(not info.is_empty(),"archive valid")
    test(info.rows.size()>115 and info.rows.size()<150,"trimmed to nine seconds")
    test(info.actors.size()==4 and not info.cuts.is_empty(),"actors and camera")
    test(info.rows.any(func(row):return row[18]=="Проверка"),"user bookmark")
    test(Library.protect(clip),"set favorite")
    viewer.back()
    await process_frame
    g.to_menu()
    await process_frame
    g.plus.active="races"
    g.plus.present()
    r.choose("watch",1)
    await process_frame
    test(g.phase=="menu" and g.screen.editor!=null,"menu standalone")
    var v=g.screen.editor
    test(v._actors.size()==4 and v.duration>8. and v.duration<10.,"menu reopened")
    v.seek(5.)
    test(v._review_cam.transform.is_finite(),"replay camera")
    test(v._colors==r.prefs.colors and is_instance_valid(v._ribbon),"archived distinct team smoke")
    v.back()
    await process_frame

func _advance():
    var dt:=1./60.
    g.player.position+=g.player.velocity*dt
    g.altitude=g.player.position.y
    g._follow(dt)
    g.formation.tick(dt)
    r.step(dt)
    g.recorder.tick(g,dt)

func _begin():
    if OS.get_environment("XDG_DATA_HOME").is_empty():
        print("Set XDG_DATA_HOME to an isolated test directory.")
        quit(2)
        return
    root.size=Vector2i(1280,720)
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
    r=g.up.races
    r.prefs.clear()
    r.ready()
    g.course_bests={}
    g.records_time=[0.,0.,0.]
    test(r.pages().size()>=5,"tablet tabs")
    for i in 4:await _race(i)
    test(r.prefs.podium.size()==5,"podium")
    g.screen.panel="hangar"
    await process_frame
    await _launch("duel")
    test(r.race.rivals.size()==1 and r.race.rivals[0].number==Cup.neighbor(r.prefs),"closest rival")
    g.to_menu()
    await process_frame
    r.choose("lead",1)
    r.choose("color1",1)
    await _display()
    await process_frame
    g.free()
    await process_frame
    print("[Championship] ",checks," checks, ",bad," failures")
    quit(int(bad!=0))
