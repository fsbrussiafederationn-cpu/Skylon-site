extends Node3D
## Single owner for per-flight state. No aircraft or effects survive _clear().
const Fleet=preload("res://fleet/catalog.gd")
const Plan=preload("res://sortie/plan.gd")
const Stores=Plan.Stores
const Kit=preload("res://cockpit/shell.gd")
const RADARS:=["Поиск","Ближний бой","Сопровождение"]
const Awareness=preload("res://sortie/awareness.gd")
var sensors=Awareness.new()
var helmet=preload("res://cockpit/helmet.gd").new()
var _warned:=true
const DEFENCE:=["Тепловые","Диполи","Смешанные"]
const TONE:=Color("8eeccb")
const AMBER:=Color("ffbb79")
const ALERT:=Color("ff795f")
var rig=preload("res://sortie/rig.gd").new()
var escape=preload("res://sortie/escape.gd").new()
var surface_sounds=preload("res://sound/panels.gd").new()
var checklist=preload("res://sortie/checklist.gd").new()
var support=preload("res://sortie/support.gd").new()
var sections=preload("res://sortie/sections.gd").new()
var crew=preload("res://sortie/human.gd").new()
var samples=preload("res://sortie/second_chance.gd").new()
var logbook=preload("res://sortie/black_box.gd").new()
var health=preload("res://sortie/systems.gd").new()
var eyes=preload("res://sortie/optics.gd").new()
var game
var cfg:Dictionary
var vehicle:=0
var state_hint:=""
var threat_type:=0
var fired_type:=0
var thermal:=12
var chaff:=12
var repeated:=0
var rwr:=0.
var bearing:=0.
var source:Node3D
var tracking:Node3D
var option:=0
var scenario
var rescue
var _strips:MeshInstance3D
var _strip_duration:=0.
var _water_held:=0.
var _next_scan:=0.
var _illumination:=false
var _thermal_contacts:Array[Node3D]=[]
var _on_strip:=0.
var _announce:=0.
var _configured:=false
var dry:=false

func setup(g,continuing:bool):
    game=g
    cfg=g.sortie.active
    vehicle=g.vehicle_id()
    g.player.deck_mode=g.sortie.current.get("deck",false)
    logbook.setup(g)
    samples.setup(g)
    health.setup(g,continuing)
    rig.setup(g)
    # Carrier and sea starts relocate the player and reset its flight profile.
    g.player._profile=health.tuned
    sensors.setup(g)
    if g.traffic:_make_dipoles()
    eyes.setup(g)
    crew.setup(g)
    g.player.add_child(surface_sounds)
    surface_sounds.setup(g)
    add_child(sections)
    sections.setup(g)
    add_child(support)
    support.setup(g)
    checklist.setup(g)
    add_child(escape)
    escape.setup(g)
    if not g.sortie.current.is_empty():
        scenario=preload("res://sortie/scenario.gd").new()
        scenario.setup(g)
        if g.sortie.current.get("rescue",false):
            rescue=preload("res://sortie/rescue.gd").new()
            add_child(rescue)
            rescue.setup(g,support.wingman)
    g.hud._layout()
    g.hud.draw.connect(_hud)
    _configured=true
    if g.sortie.current.size()>0:g._follow(.15)
    print("[Sortie] ",vehicle," set ",g.sortie.slot(vehicle)+1," radar ",cfg.radar," view ",cfg.view," mission ",g.sortie.current.get("type","solo"))

func _make_dipoles():
    var kit=Kit.new()
    var rng:=RandomNumberGenerator.new()
    rng.seed=8764
    for i in 74:
        var p:=Vector3(rng.randf_range(-4.,4.),rng.randf_range(-2.,2.),rng.randf_range(-1.,5.))
        kit.beam(p,p+Vector3(.32,.44,.55).rotated(Vector3.UP,i*1.6),.089,.046,Color("d3f0ff"))
    var mat:=StandardMaterial3D.new()
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.vertex_color_use_as_albedo=true
    mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    _strips=kit.finished(self,"Dipoles",mat)
    _strips.hide()

func round_id()->int:
    var rail=game.craft.wing
    if rail and rail.alternate and cfg.seek==2 and cfg.get("round_id",0)==0:return rail.key_at(rail.count-1)
    return Stores.resolve(vehicle,cfg,game.craft.wing.count if game.craft.wing else 0)

func guidance()->int:
    return Stores.mode(round_id())

func guidance_name()->String:
    return Stores.caption(round_id())

func radar_round()->bool:
    return Stores.radio(round_id())

func can_track(other:Node3D)->bool:
    if not other or vehicle not in Awareness.EQUIPPED or not health.radar_on():return false
    if game.focus_ring and other==game.focus_ring.current and cfg.radar==2:return true
    if cfg.radar==1:
        var d:Vector3=game.player.to_local(other.position)
        return d.z<0. and absf(d.x)<-d.z*.89
    return cfg.radar!=2 or not is_instance_valid(tracking) or other==tracking

func radar_range()->float:
    var span:float=9000. if cfg.radar==1 else 6000.
    return span*(1.-health.spar.wear[health.Panels.DISH]*.006) if health.radar_on() else 0.

func radar_show(other:Node3D)->bool:
    if not health.radar_on() or vehicle not in Awareness.EQUIPPED:return false
    if cfg.radar==2:return other==tracking
    return can_track(other)

func enter_scan(other:Node3D)->bool:
    if not radar_round():return true
    if health._jammed:return false
    return can_track(other) and game.player.position.distance_squared_to(other.position)<=radar_range()*radar_range()

func on_warning(actor:Node3D,key:=-1):
    _illumination=false
    source=actor
    threat_type=int(Stores.radio(key)) if key>=0 else repeated%2
    repeated+=1
    sensors.launched(key if key>=0 else (2 if threat_type==1 else 301))
    _warned=sensors.warning_available()
    if not _warned:
        rwr=0.
        return
    rwr=3.5
    _announce=0.
    _direction()
    game._say("Пуск   /   "+("ИК  ·  тепловые ловушки" if threat_type==0 else "РЛ  ·  диполи"))

func _direction():
    if is_instance_valid(source):
        var d:Vector3=game.player.to_local(source.position)
        bearing=atan2(d.x,-d.z)

func _defend():
    var g=game
    if g.free_flight or g.flare_cd>0. or g.phase!="flight":return
    var use_flare:bool=cfg.counter!=1 and thermal>0
    var use_dipole:bool=cfg.counter!=0 and chaff>0
    if not use_flare and not use_dipole:
        g._say("Запас помех исчерпан")
        return
    if use_flare:
        thermal-=1
        g.sparks.embers.open(g.player,true)
    if use_dipole and _strips:
        chaff-=1
        _strips.global_transform=g.player.global_transform
        _strips.position+=g.player.basis.z*5.
        _strip_duration=3.3
        _strips.show()
        _strips.reset_physics_interpolation()
    g.sound.cue("flare")
    g.flare_cd=8. if use_flare and use_dipole else 4.5
    if g.warning<=0.:return
    if (threat_type==0 and use_flare) or (threat_type==1 and use_dipole):
        g.sparks.break_reply()
        g.warning=0.
        rwr=0.
        g.alert_time=randf_range(9.,16.)
        g._say("Захват сорван   /   "+("Тепловые" if threat_type==0 else "Диполи"))
    elif _warned:g._say("Нужны "+("тепловые ловушки" if threat_type==0 else "диполи"))

func action(key:String)->bool:
    if not _configured:return false
    var g=game
    if crew.step<3 and key not in ["pause","camera"]:
        if key in ["power","skip"]:crew.press()
        return true
    if crew.unconscious>0. and key not in ["pause","camera"]:return true
    if rig.action(key):return true
    match key:
        "status":checklist.toggle()
        "eject":
            if g.player.airborne and Fleet.jet(vehicle):
                escape.requested=true
                g._finish("Катапультирование")
            else:g._say("Катапультирование недоступно")
        "systems":
            g.action("pause")
            if g.screen:g.screen._click("ops_live")
        "camera":
            if not eyes.strict:return false
            eyes.head=Vector2.ZERO
            g.hud.center_view()
            g._say("Обзор по центру   /   только кабина")
        "watch":
            if not eyes.strict:return false
            g._say("Доступен только вид из кабины")
        "flare":_defend()
        "gear":
            if health.gear_fault:g._say("Шасси повреждены")
            elif health.released:g._say("Резервный выпуск · уборка заблокирована")
            elif health.jammed_gear:g._say("Нет давления · Борт → Резервный выпуск")
            elif g.player.afloat:g._say("Для выхода на сушу взлети с воды")
            else:return false
        "flap":
            if not health.flap_fault:return false
            g._say("Закрылки повреждены")
        "visor":
            if health._jammed:g._say("Нет питания шлема")
            elif Fleet.jet(vehicle):
                cfg.visor=1-cfg.visor
                g._say("Нашлемный прицел" if cfg.visor else "Прицел по курсу")
        "optic":
            if not health._jammed:eyes.cycle()
            g._say(Plan.OPTICS[eyes.glasses] if not health._jammed else "Отказ электрики")
        "radar":
            if not sensors.equipment() or not health.radar_on():
                g._say("Отказ РЛС" if sensors.equipment() else "На борту нет РЛС")
                return true
            cfg.radar=(cfg.radar+1)%3
            tracking=null
            g._say(RADARS[cfg.radar])
        "counter":
            cfg.counter=(cfg.counter+1)%3
            g._say(DEFENCE[cfg.counter])
        "extinguish":g._say(health.extinguish())
        "jettison":g._say(health.dump(true))
        "drain":g._say(health.dump(false))
        "quick":
            var act:String=quick()
            if act!="":action(act)
        _:return false
    return true

func quick()->String:
    if health.burning:return "extinguish"
    if vehicle==13:return "hook" if rig.approach or game.gear_down else "wing"
    if vehicle==14:return "vector"
    if rig.chute and not game.player.airborne and game.player.speed>6. and (not rig.chute_spent or rig.chute_open):return "chute"
    if vehicle==15 and game.traffic:return "turret"
    if game.traffic and sensors.equipment():return "radar"
    return "optic"

func _quick_name(key:String)->String:
    match key:
        "wing":return "КРЫЛО"
        "hook":return "ГАК  ↓" if rig.hook_down else "ГАК"
        "extinguish":return "ТУШИТЬ"
        "chute":return "ОТЦЕПИТЬ" if rig.chute_open else "ПАРАШЮТ"
        "vector":return "МАРШ" if rig.vector_mode else "ВВП"
        "turret":return "ТУРЕЛЬ"
        "radar":return ["ПОИСК","БЛИЖНИЙ","ЦЕЛЬ"][cfg.radar]
    return ["НОЧЬ","ОПТИКА","ТЕПЛО"][eyes.glasses]

func _scan(dt:float):
    # Expensive line-of-sight queries run at 6 Hz, never in the HUD draw callback.
    _next_scan-=dt
    if _next_scan>0.:return
    _next_scan=.16
    var g=game
    sensors.scan()
    _illumination=sensors.stage in [1,2]
    if _illumination:source=sensors.emitter
    _thermal_contacts.clear()
    if eyes.glasses==2 and not health._jammed:
        for bot in g.traffic.bots:
            if bot.visible and g.player.position.distance_squared_to(bot.position)<1500.*1500. and g._seen_by(g.camera,bot):
                _thermal_contacts.append(bot)
                if _thermal_contacts.size()==6:break

func step(dt:float):
    var g=game
    var p=g.player
    if eyes.strict and g.distance_mode!=2:g.distance_mode=2
    sections.tick(dt)
    support.tick(dt)
    checklist.tick(dt)
    rig.tick(dt)
    if g.phase=="end":return
    if g.traffic:
        _scan(dt)
        if _illumination and g.warning<=0.:_direction()
        if cfg.radar==2:
            if g.focus_ring.ready:tracking=g.focus_ring.current
            if tracking and (not tracking.visible or p.position.distance_squared_to(tracking.position)>radar_range()*radar_range()):tracking=null
        if _strip_duration>0.:
            _strip_duration=maxf(.0,_strip_duration-dt)
            var life:=3.3-_strip_duration
            _strips.position+=Vector3.DOWN*dt*4.6
            _strips.scale=Vector3.ONE*(.36+life*3.2)
            _strips.transparency=smoothstep(1.75,3.3,life)
            if _strip_duration==0.:_strips.hide()
        if g.warning>0. and _warned and sensors.receiver():
            rwr=g.warning
            _direction()
            _announce-=dt
            if _announce<=0.:
                _announce=.24+rwr*.17
                g.sound.cue("chime",.34,1.3+(3.5-rwr)*.16)
        else:rwr=0.
    if not p.airborne and p.speed<.35 and g._at_base(p.position):
        _on_strip+=dt
        if _on_strip>=4.:
            thermal=12
            chaff=12
            if p.is_rotor() and g.comet_view and g.comet_view.remaining<g.comet_view.CAPACITY:
                g.comet_view.remaining=g.comet_view.CAPACITY
                g._say("Ракетный блок пополнен   /   60")
    else:_on_strip=0.
    if p.afloat:
        _water_held+=dt
        if g.sortie.current.get("water",false) and _water_held>3. and p.speed<11. and not dry:
            dry=true
            g.score=1
            g._finish("Приводнение выполнено",true)
            return
    else:_water_held=0.
    if health._jammed and eyes.glasses!=0:
        eyes.glasses=0
        eyes.apply()
    if rescue:rescue.tick(dt)
    elif scenario:scenario.tick(dt)

func _hud():
    var g=game
    if not _configured or g.paused or g.phase not in ["flight","runway"] or not is_instance_valid(g.hud) or g.hidden_ui:return
    var h=g.hud
    if h.system_tray.has_area():
        var key:=quick()
        h._system_keys(key,_quick_name(key),eyes.glasses>0 or health.burning or (key=="radar" and cfg.radar>0) or (key=="hook" and rig.hook_down))
    if rig._point_in>0.:
        var k:Vector2=rig.cursor
        h.draw_arc(k,17.,0.,TAU,24,TONE,2.,true)
        h.draw_circle(k,2.7,TONE)
    if (rwr>0. or _illumination) and g.traffic:
        var d:=Vector2(sin(bearing),-cos(bearing))
        var c:Vector2=h.size*.5+d*137.
        var side:=d.orthogonal()
        var color:=ALERT if rwr>0. and int(rwr*5.)%2==0 else AMBER
        h.draw_line(c+d*13.,c+side*11.,color,3.,true)
        h.draw_line(c+d*13.,c-side*11.,color,3.,true)
        if rwr>0.:h._text("%s %.1f"%["ИК" if threat_type==0 else "РЛ",rwr],c-d*18.,16,color)
        else:h._text(Awareness.STAGE[sensors.stage],c-d*22.,14,color)
    if cfg.visor and g.traffic:helmet.paint(h,self)
    if rig.approach and not eyes.strict:
        var t:Vector3=rig.approach.PLAN-Vector3(6.5,0.,-73.)
        if not h.looking and not Input.is_key_pressed(KEY_V):
            # Share the reserved lower strip with free-look. Leave the wings,
            # touchdown point and the sight line clear throughout the approach.
            var c:Vector2=h._reserved[4].get_center()
            var meters:float=t.distance_to(g.player.position)
            var remaining:String="%.1f км"%(meters*.001) if meters>=1000. else "%d м"%roundi(meters)
            var hook:String="ТРОС ЗАЦЕПЛЕН" if rig.hooked else ("ГАК ОПУЩЕН" if rig.hook_down else "ГАК ПОДНЯТ")
            var tone:Color=TONE if rig.hook_down else AMBER
            h._plate(Rect2(c-Vector2(158.,20.),Vector2(316.,40.)),h.EDGE,false)
            h._text("ПАЛУБА  %s    /    %s"%[remaining,hook],c,16,tone)
        if g.camera.to_local(t).z<-.5:
            var point:Vector2=g.camera.unproject_position(t)/Vector2(g.camera.get_viewport().size)*h.size
            h.draw_arc(point,11.,0.,TAU,24,TONE,2.,true)
    if eyes.glasses==2 and g.traffic:
        for bot in _thermal_contacts:
            if is_instance_valid(bot) and bot.visible and g.camera.to_local(bot.position).z<-.5:
                var point:Vector2=g.camera.unproject_position(bot.position)/Vector2(g.camera.get_viewport().size)*h.size
                var scale:=clampf(4600./maxf(1.,g.player.position.distance_to(bot.position)),3.,12.)
                h.draw_line(point-Vector2.RIGHT*scale,point+Vector2.RIGHT*scale,Color("fffff1c0"),2.4,true)
                h.draw_line(point-Vector2.DOWN*scale*.72,point+Vector2.DOWN*scale*.72,Color("fffffff5"),2.,true)
    if scenario and not rescue:scenario.paint(h)
