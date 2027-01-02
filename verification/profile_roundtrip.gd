extends SceneTree
# Boot the real compiled assets of the Android release using Godot 4.7.2.
var failures:=0
var checks:=0
func check(ok:bool,msg:String):
    checks+=1
    if not ok:
        push_error(msg)
        failures+=1
func _initialize():call_deferred("run")
func add_flankers(g):
    check(g.buy_vehicle(11) and g.buy_vehicle(12),"previous release purchases")
    g.service.airframes[12].skin=1
    g.service.airframes[11].land=16
    var course=load("res://physics/syllabus.gd")
    g.options_v6.aero[course.key(12,1)]=84

func run():
    var version:String=ProjectSettings.get_setting("application/config/version","")
    var stage:=OS.get_environment("CHECK_STAGE")
    var legacy:=OS.get_environment("CHECK_SOURCE_CODE")=="17"
    var sandbox:=OS.get_environment("PZ_ROUNDTRIP_DIR")
    if sandbox.is_empty() or not OS.get_user_data_dir().begins_with(sandbox+"/") or stage not in ["write","migrate","reopen"]:
        push_error("Use verification/profile_update.py with two known APKs")
        quit(1)
        return
    print("[Profile] ",version," / ",stage)
    var g=load("res://main.tscn").instantiate()
    root.add_child(g)
    g.set_physics_process(false)
    await process_frame
    var iopath:=sandbox+"/serial.txt"
    if stage=="write":
        check(version=="1.4.3" if legacy else version in ["1.5.0","1.6.0","1.6.1","1.6.2","1.6.3","1.6.4","1.6.5","1.6.6","1.6.7","1.7.0"],"source version")
        g.callsign="Альтаир"
        g.gold=50179
        g.xp=4576
        g.runs=123
        g.service.airframes[10].m=177653
        g.service.airframes[10].land=7
        g.service.airframes[10].number=65
        g.service.fleet[1].s=6789
        g.hud_scales["gear"]=115
        g.hud_opacity["gear"]=85
        g.radio_on=false
        g.show_fps=true
        check(g.redeem_code("Skylon")=="","fixture credit")
        check(g.buy_vehicle(3) and g.buy_vehicle(10),"legacy purchases")
        if not legacy:add_flankers(g)
        if version in ["1.6.5","1.6.6","1.6.7","1.7.0"]:
            g.sortie.preset(1,1).round_id=202
            g.sortie.preset(4,2).round_id=3402
            g.instruments=[true,false,false,false,false,false,false,false,false,false]
        if version in ["1.6.4","1.6.5","1.6.6","1.6.7","1.7.0"]:
            g.sortie.preset(1).seek=2
            g.sortie.preset(1).fab=1
            g.sortie.preset(1).hardpoints=3
            g.instruments=[true,false,false,false,false,false,false,false,false,false]
        if version=="1.7.0":
            g.sortie.data.realism=2
            g.sortie.data.patches=true
            g.sortie.data.logbook[1]={"runs":7,"landings":1,"repairs":2,"list":[{"date":"2026-12-27","repairs":2,"landings":1,"mask":4,"region":3,"seconds":1157}]}
        check(g.save_state()==OK,"legacy save")
        var f:=FileAccess.open(iopath, FileAccess.WRITE)
        f.store_line(g.service.serial)
        f.close()
    else:
        check(version=="1.7.1","upgrade version")
        check(g.service.serial==FileAccess.get_file_as_string(iopath).strip_edges(),"serial")
        check(g.callsign=="Альтаир" and g.xp==4576 and g.runs==123,"profile, history and XP")
        check(g.owns_vehicle(10) and g.owns_vehicle(3),"legacy fleet")
        check(g.service.airframes[10].m==177653 and g.service.airframes[10].land==7 and g.service.airframes[10].number==65,"old flight stats")
        check(g.service.fleet[1].s==6789,"old default statistics")
        check(g.service.airframes.has(11) and g.service.airframes.has(12),"extended profile")
        check(g.hud_scales.get("gear",0.)==115 and g.hud_opacity.get("gear",0.)==85,"controls")
        check(not g.radio_on and g.show_fps,"preferences")
        check(g.rita_on==(stage=="migrate"),"independent voice preference")
        check(not g.redeem_code("Skylon").is_empty(),"no duplicated promotion")
        if OS.get_environment("CHECK_SOURCE_CODE") in ["24","25","26","27"]:
            check(g.sortie.preset(1,1).round_id==202 and g.sortie.preset(4,2).round_id==3402,"named stores on inactive slots")
            check(g.instruments==[true,false,false,false,false,false,false,false,false,false],"manually hidden scales preserved")
        if OS.get_environment("CHECK_SOURCE_CODE") in ["23","24","25","26","27"]:
            var old=g.sortie.preset(1)
            check(old.round_id==0 and old.seek==2 and old.fab==1 and old.hardpoints==3,"existing mixed rack and bombs")
        check(g.sortie.data.schema==2,"per-airframe journal schema")
        if stage=="migrate":
            if OS.get_environment("CHECK_SOURCE_CODE")=="27":
                check(g.sortie.data.realism==2 and g.sortie.data.patches and g.sortie.data.logbook[1].list[0].seconds==1157,"previous journal and realism")
            else:
                check(g.sortie.data.realism==0 and not g.sortie.data.patches and g.sortie.data.logbook.is_empty(),"unmodified legacy experience")
            g.sortie.data.realism=1
            g.sortie.data.patches=true
            g.sortie.data.logbook[1]={"runs":7,"landings":1,"repairs":2,"list":[{"date":"2026-12-27","repairs":2,"landings":1,"mask":4,"region":3,"seconds":1157}]}
            if OS.get_environment("CHECK_SOURCE_CODE")=="23":
                check(g.instruments==g.STANDARD_INSTRUMENTS,"first HUD migration")
            g.instruments=[true,false,false,false,false,false,false,false,false,false]
            g.sortie.preset(12).round_id=1901
            g.sortie.preset(3).round_id=1004
            if legacy:
                check(g.gold==80179 and g.vehicle_id()==10,"pre-1.5.0 balance and selection")
                check(not g.owns_vehicle(11) and not g.owns_vehicle(12),"no unexpected unlocks")
                add_flankers(g)
            check(g.gold==40179 and g.vehicle_id()==12,"old balance and selection")
            check(g.owns_vehicle(11) and g.owns_vehicle(12) and g.service.airframes[11].land==16,"previous release roster")
            check(g.service.airframes[12].skin==1 and g.service.airframes[11].skin==0,"previous release paint")
            check(not g.owns_vehicle(13) and not g.owns_vehicle(16),"new aircraft initially locked")
            check(g.buy_vehicle(13) and g.buy_vehicle(16),"new purchases")
            check(g.service.airframes[13].number==0 and g.service.airframes[16].number==0 and not g.sortie.data.paint.has(13) and not g.sortie.data.paint.has(16),"new default paints")
            g.sortie.data.skills=[1,3,2]
            g.sortie.data.mods[13]=[2,1,1,0]
            g.sortie.data.research[1]=270
            g.sortie.data.arena[4]=PackedInt32Array([0,2,4,0,3,4,4,4,4,4,4,4,4,4,4,4,4,4,4,4])
            g.sortie.data.editor[1]={"type":1,"goal":7}
            var edited=PackedByteArray()
            edited.resize(49)
            edited[2]=4
            g.sortie.data.maps[1]={"region":1,"cells":edited}
            g.sortie.data.campaigns[2]={"chapter":2,"tries":1,"bonus":false}
            g.sortie.set_slot(13,2)
            g.sortie.preset(13).seek=2
            g.rita_on=false
            g.hud_scales["pulse"]=155
            g.hud_scales["stick"]=75
            check(g.save_state()==OK,"new save")
        else:
            check(g.sortie.data.realism==1 and g.sortie.data.patches and g.sortie.data.logbook[1].list[0].mask==4,"settings and journal reopened")
            check(g.hud_scales.get("pulse")==155 and g.hud_scales.get("stick")==75,"independent fire and stick sizes")
            check(g.sortie.preset(12).round_id==1901 and g.sortie.preset(3).round_id==1004,"two new loadouts")
            check(g.instruments==[true,false,false,false,false,false,false,false,false,false],"respect customised HUD after migration")
            check(g.gold==179 and g.vehicle_id()==16,"reopened with purchase")
            check(g.owns_vehicle(13) and g.owns_vehicle(16),"new licences")
            check(g.sortie.slot(13)==2 and g.sortie.preset(13).seek==2,"loadout")
            check(g.sortie.modules(13)==[2,1,1,0] and g.sortie.data.skills==[1,3,2],"modules and crew")
            check(g.sortie.research_value(1)==270 and g.sortie.data.arena[4][1]==2,"research and bases")
            check(g.sortie.data.editor[1].goal==7 and g.sortie.data.maps[1].cells[2]==4,"edits")
            check(g.sortie.data.campaigns[2].chapter==2,"campaign")
            check(g.owns_vehicle(11) and g.owns_vehicle(12),"new fleet")
            check(g.service.airframes[12].skin==1 and g.service.airframes[11].skin==0,"independent paints")
            g.select_vehicle(12)
            check(g.options_v6.aero.get("skill_12_01",0)==84 and g.up.aero._best(1)>0,"persisted lesson")
            g.select_vehicle(16)
            check(g.up.aero._best(1)==0,"lessons belong to one airframe")
            g.quality=1
            g.free_flight=false
            g.mission=-1
            await g.launch()
            check(g.traffic and g.traffic.bots.size()==20,"live map launched")
            check(g.sector and g.sector.centers.size()==4 and g.sector._positions.size()==16,"ground targets in compiled game")
            check(g.sortie.live.crew.level==1 and g.sortie.live.sensors.tracks.size()==20,"realism and tracks")
            check(g.vehicle_id()==16 and g.hud.plot!=null,"new display and selection")
            g.to_menu()
    g.queue_free()
    await create_timer(.48).timeout
    print("[Profile] ",stage," ",checks," checks, ",failures," failures")
    quit(int(failures>0))
