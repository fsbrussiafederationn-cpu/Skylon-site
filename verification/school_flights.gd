extends "res://verification/map_test.gd"
## Integration checks for school demonstrations. Run against an empty XDG_DATA_HOME.
## All rotations are flown with normal controls. No scripted aircraft transforms.
## Pass aircraft IDs after -- for a quick subset. PZ_GUIDES (optional) is
## an absolute output directory. Set it to rebuild the bundled examples from
## successful attempts, at twelve samples per second without any actor videos.
const Course=preload("res://physics/syllabus.gd")
const Cues=preload("res://physics/instruction.gd")
const Fleet=preload("res://fleet/catalog.gd")
const DT:=1./60.
var g
var a
func _test()->void:
    if FileAccess.file_exists("user://pilot.cfg"):
        push_error("Use an empty profile directory for flight tests")
        quit(2)
        return
    g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    g.purchases=range(3,Fleet.COUNT)
    g.region=0
    g.simulation=1
    g.weather=0
    a=g.up.aero
    await process_frame
    var ids:=OS.get_cmdline_user_args()
    if ids.is_empty():
        for id in Fleet.COUNT:ids.append(str(id))
    var folder:=OS.get_environment("PZ_GUIDES")
    for val in ids:
        var id:=int(val)
        if id<0 or id>=Fleet.COUNT:
            check(false,"Invalid aircraft ID")
            continue
        for ex in Course.ordered(id):
            g.screen._select(id)
            a.prefs.exercise=ex
            a.choose("coach",1)
            for i in 12:
                await process_frame
                if g.phase=="flight" and not g.starting:break
            var p=g.player
            var h=g.hud
            var tutor=a.instructor
            var c=a._coach
            tutor.waiting=false
            var start:Vector3=p.position
            var flipped:=false
            var count:=0
            var first:=true
            var rotate:float=p.takeoff_speed
            var phase:=0
            var when:=0.
            var example:=PackedFloat32Array()
            if folder!="":capture(example,g)
            for j in 21000:
                var s:=Vector2.ZERO
                var yaw:=0.
                var brake:=false
                var arc:=absf(rad_to_deg(c._turns))
                if ex==1:
                    if -p.basis.z.y>.984 and not flipped:flipped=true
                    if not flipped:s.y=1.
                    elif c._stage==0:
                        g.throttle=0.
                        brake=true
                    elif c._stage==1:
                        g.throttle=.73
                        s.y=-.35
                    else:
                        g.throttle=.9
                        s.y=clampf(-p.pitch*1.35,-1.,1.)
                elif ex==2:
                    brake=true
                    if tutor.cue in ["right_soft","left_soft"]:s=Cues.stick(tutor.cue,false)
                elif ex==3:
                    brake=true
                    s.y=1.
                elif ex==4:
                    if not c.active and (p.speed>p.takeoff_speed*.84 or p.velocity.y> -3.):brake=true
                    elif not c._spin_count:
                        yaw=1.
                        g.throttle=.74
                    else:g.throttle=.85
                elif ex==5:
                    if c._hold>0.:
                        phase=0
                        when=g.clock
                    elif phase==0 and absf(p.pitch)<.07 and absf(p.roll)<.085:
                        phase=1 if c.last!=7 and c._loop.peak<.25 else 2
                        when=g.clock
                    if phase==1:
                        s.x=1.
                        if g.clock-when>6.:phase=0
                    elif phase==2:
                        s.y=1.
                        if g.clock-when>35.:phase=0
                    else:s=Vector2(clampf(-p.roll*2.35,-1.,1.),clampf(-p.pitch*3.1,-.7,.7))
                elif ex in [6,7]:
                    if not p.airborne:
                        g.throttle=0.
                        brake=true
                    else:
                        var dist:float=p.position.z-770.
                        var y:float=p.position.y
                        var v:float=p.speed
                        var early:bool=p.position.z>3000.
                        var target_speed:float=rotate*(1.46 if early else 1.253)
                        if not early and not p._fixed_gear:
                            if not g.gear_down:g.action("gear")
                            elif not g.flap_down:g.action("flap")
                        var demand:=clampf(atan2(-y,maxf(20.,dist)),-.131,-.016)
                        if y<10.:demand=-.026
                        var slope:float=p.pitch
                        s.y=clampf((demand-slope)*2.8,-.4,.4)
                        g.throttle=clampf((.13 if early else .4)+(target_speed-v)*.05,.02,.72) if y>11. else 0.
                        brake=v>target_speed*1.13
                elif ex==8:s.y=1.
                elif ex==9:s.x=1.
                elif ex==10:
                    var bank:=1.04 if arc<170. else 0.
                    s=Vector2(clampf((bank-p.roll)*1.8,-1.,1.),clampf(.17+(.14-p.pitch)*1.5,-.4,.7))
                elif ex==11 and first:g.action("acro")
                elif ex==12:yaw=1. if p.heading<3.12 else 0.
                elif ex==13:
                    if p.position.x-start.x<22.:s=Vector2(.42,0.)
                    elif not p.rotor.hold:g.action("acro")
                elif ex==14:
                    if first:g.action("gear")
                    if p.position.y-start.y>32. and not p.rotor.hold:g.action("acro")
                first=false
                h.stick=s
                h.rudder=yaw
                h.brake=brake
                g._physics_process(DT)
                count=maxi(count,tutor.index)
                if folder!="" and (j%5==4 or c.stamp>0):capture(example,g)
                if c.stamp>0 or g.phase in ["end","menu"] or c.finished:break
            var label:="%s / %s"%[id,Course.TITLES[ex]]
            print("DRILL ",label,"   ",c.result if c.result else "unfinished","   step ",count,"   t=",snappedf(c.time,.1),"   turn=",roundi(rad_to_deg(c._turns)))
            var passed:bool=c.stamp==1 and not c.failed and c.stars>0 and tutor.review and not g.phase in ["end","menu"]
            check(passed,label+"  "+c.result)
            if passed and folder!="":save_example(folder,id,ex,example)
            g.to_menu()
            await process_frame
    g.queue_free()
    await create_timer(.48).timeout
    print("[School flights] %d checks, %d errors"%[checks,errors])
    quit(1 if errors else 0)

func capture(frames:PackedFloat32Array,game):
    var p=game.player
    var h=game.hud
    var q:Quaternion=p.basis.get_rotation_quaternion()
    var coach=game.up.aero.instructor
    var pose:=PackedFloat32Array([p.position.x,p.position.y,p.position.z,q.x,q.y,q.z,q.w,
        h.stick.x,h.stick.y,h.rudder,game.throttle,p.gear,p.flap,float(h.brake),float(p.airborne),
        p.speed,float(coach.index),coach.progress,float(p.rotor.hold) if p.is_rotor() else 0.])
    frames.append_array(pose)

func save_example(folder:String,id:int,ex:int,frames:PackedFloat32Array):
    var path:=folder.path_join("%02d-%02d.bin"%[id,ex])
    var dest:=FileAccess.open_compressed(path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
    if dest==null:
        check(false,"Could not create "+path)
        return
    dest.store_buffer(frames.to_byte_array())
    dest.close()
