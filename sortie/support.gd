extends Node3D
## The controller reserves the runway, not the entire map. The inspection
## flight is friendly scenery and is never registered in the hostile pool.
const Fleet=preload("res://fleet/catalog.gd")
const Sections=preload("res://sortie/sections.gd")
const N:=36
var game
var wingman:Node3D
var priority:=false
var report:=""
var side:=-1
var elapsed:=0.
var _clock:=0.
var _clear:=0.
var _lights:MultiMeshInstance3D
var _sign:=1.
var _offset:=Vector3.ZERO
var _spoken:=false
var _bank:=0.

func setup(g):
    game=g
    name="AirfieldSupport"
    var id:int=2 if Fleet.prop(g.vehicle_id()) and not Fleet.bomber(g.vehicle_id()) else 11
    if g.sortie.current.get("rescue",false):
        id=11
        wingman=preload("res://planes/aircraft.gd").new()
        wingman.setup(id)
    else:wingman=g._bot(id)
    wingman.name="Inspection"
    wingman.set_meta("team",0)
    wingman.set_meta("vehicle_id",id)
    wingman.hide()
    add_child(wingman)
    # Two threshold runs, one MultiMesh, no point lights or shadow casters.
    var lens:=SphereMesh.new()
    lens.rings=2
    lens.radial_segments=6
    var m:=StandardMaterial3D.new()
    m.albedo_color=Color("ffb747")
    m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    m.emission_enabled=true
    m.emission=Color("ff642f")
    m.emission_energy_multiplier=1.45
    lens.material=m
    var lights:=MultiMesh.new()
    lights.transform_format=MultiMesh.TRANSFORM_3D
    lights.mesh=lens
    lights.instance_count=N
    for i in N:
        var row:=int(i/4)
        var s:=1. if i%2 else -1.
        var end:=1. if i%4>=2 else -1.
        var base:=Vector3(s*(34.+row*1.25),1.25,end*(1438.+row*31.))
        base.y=game._ground(base)+.96
        lights.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(2.1,1.3,2.1)),base))
    _lights=MultiMeshInstance3D.new()
    _lights.name="Threshold"
    _lights.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _lights.multimesh=lights
    _lights.hide()
    add_child(_lights)

func connected()->bool:
    var h=game.sortie.live.health
    return h.parts[2]>=18. and not h._jammed

func _message(text:String):
    var book=game.sortie.live.logbook
    book.add(text,book.RESCUE)
    game._say(text)
    if game.radio and game.radio_on and not game.radio.rita.busy():
        game.radio.squelch.stream=game.radio.rita.Bank.CLIPS.MessageBegin
        game.radio.squelch.play()

func call_tower():
    if not connected():
        game._say("Нет связи с диспетчером")
        return
    if game.escort or game.player.deck_mode:
        game._say("Нет связи с домашней ВПП")
        return
    if not priority and not game.player.airborne:
        game._say("Запрос доступен в воздухе")
        return
    reserve(not priority)

func reserve(value:bool):
    priority=value
    _clear=0.
    if game.traffic:game.traffic.priority=value
    _lights.visible=value
    _message("Вышка · освобождаем домашнюю ВПП" if value else "Вышка · полоса открыта")

func request(i:int):
    if not connected():
        game._say("Нет связи с ведомым")
        return
    if not game.player.airborne or game.altitude<35.:
        game._say("Для осмотра набери высоту")
        return
    if game.sortie.live.get("rescue"):
        game._say("Ведомый сам нуждается в помощи")
        return
    side=clampi(i,0,1)
    elapsed=0.
    _sign=1. if side else -1.
    _offset=Vector3(_sign*67.,14.,188.)
    _spoken=false
    report="Подхожу справа" if side else "Подхожу слева"
    _message("Ведомый · "+report.to_lower())
    wingman.show()
    _place(0.)
    wingman.reset_physics_interpolation()

func outside(i:int)->String:
    var h=game.sortie.live.health
    var s=h.spar
    var visible:="справа" if i else "слева"
    if s.missing(i):return "Нет консоли "+visible
    if s.lost(Sections.OUTER+i):return "Нет законцовки "+visible
    if s.lost(Sections.TAIL):return "Хвост оторван"
    if h.burning and h._thermal_id-4==i:return "Огонь "+visible
    if h.leak>0. and i==0:return "За левым крылом светлый след"
    if game.gear_down and (h.locks&(1<<i))==0:return "Стойка "+visible+" не вышла"
    if game.gear_down and (h.locks&4)==0:return "Носовая стойка не вышла"
    if absf(h.panels.x-h.panels.y)>.15:return "Закрылки стоят по-разному"
    if s.wear[i]+s.wear[2+i]>5.:return "Вижу пробоины "+visible
    return ("Справа" if i else "Слева")+" снаружи всё цело"

func _place(dt:float):
    var p=game.player
    var span:float=Fleet.SPAN[game.vehicle_id()]
    var arm:=maxf(21.,span*1.16)
    var join:=smoothstep(0.,5.3,elapsed)
    var leave:=smoothstep(9.4,15.,elapsed)
    var slot:=Vector3(_sign*arm,-1.7,-2.5)
    _offset=Vector3(_sign*67.,14.,188.).lerp(slot,join)+Vector3(_sign*140.,80.,-234.)*leave
    var pos:Vector3=p.to_global(_offset)
    pos.y=maxf(game._ground(pos)+10.,pos.y)
    _bank=lerpf(_bank,(.14*(1.-join)-leave*.52)*_sign,1.-exp(-dt*3.))
    wingman.global_transform=Transform3D(p.global_basis*Basis(Vector3.BACK,_bank),pos)

func tick(dt:float):
    if priority:
        _clock+=dt
        _lights.visible=fmod(_clock,1.2)<.84 and game.player.position.length_squared()<8500.*8500.
        if game.player.airborne:_clear=0.
        elif game._at_base(game.player.position) and game.player.speed<4.:
            _clear+=dt
            if _clear>8.:reserve(false)
    if side<0:return
    elapsed+=dt
    if not game.player.airborne or elapsed>=15. or not connected():
        if not _spoken:report="Осмотр прерван"
        side=-1
        wingman.hide()
        return
    _place(dt)
    if not _spoken and elapsed>=5.4:
        report=outside(side)
        _message("Ведомый · "+report)
        _spoken=true
