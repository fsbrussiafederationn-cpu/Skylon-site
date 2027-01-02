extends Node3D
## The local origin is at tyre contact height. Forward is -Z.
## All airborne LODs have one vertex-coloured surface, no texture reads.
const HUB := Vector3(-0.006314, 1.827376, -3.526532)
const GLOW_ANCHORS := [Vector3(0.657, 2.4112, 8.042), Vector3(1.477, 2.3405, 8.48)]
const BOT_MODELS := [
    preload("res://planes/0bot.res"),
    preload("res://planes/1bot.res"),
    preload("res://planes/2bot.res")
]
const FLANKER_LOD:=[preload("res://planes/11bot.res"),preload("res://planes/12bot.res")]
const BODY_MODELS := [
    preload("res://planes/0body.res"),
    preload("res://planes/1body.res"),
    preload("res://planes/2body.res")
]
const DOWN := [preload("res://planes/0down.res"), preload("res://planes/1down.res")]
const UP := [preload("res://planes/0up.res"), preload("res://planes/1up.res")]

const MOVING := [
    preload("res://planes/0parts.scn"),
    preload("res://planes/1parts.scn"),
    preload("res://planes/2parts.scn")
]
const MAIN_AXLE := Vector3(0,0.372,-2.1995)

const Fleet=preload("res://fleet/catalog.gd")
const Wing=preload("res://flight/wing_display.gd")
var wing:Wing
var model_id:=-1
var _fleet_model
var _fleet_stick:=Vector2.ZERO
var _fleet_yaw:=0.
var _kind := 0
var _parts: Dictionary[String, Node3D] = {}
var _travel := -1.0
const Tyres=preload("res://planes/tyres.gd")
var tyres:=Tyres.new()
var _wheel_angle := 0.0
var _nose_angle := 0.0
var _tail_angle := 0.0
var _gear: MeshInstance3D
var _doors: MeshInstance3D
# -1/2 mean that no local damage override is present (e.g. gallery).
var panel_flaps:=Vector2(-1.,-1.)
var aileron_hold:=Vector2(2.,2.)
var leg_loss:=0:
    set(value):
        if leg_loss!=value:_travel=-1.
        leg_loss=value
var engine_out:=0:
    set(value):
        if _material and value!=engine_out:_material.set_shader_parameter("running",Vector2(float((value&1)==0),float((value&2)==0)))
        engine_out=value
var _prop: MeshInstance3D
var _glow: MeshInstance3D
var _material: ShaderMaterial
var _oscillator := 0.0
var _visual: Node3D
# Only the selected plane uses high-resolution textures. Bot meshes and
# the global preloads stay small. One material is reused across every flap.
var _quality := -1
var _paint:ShaderMaterial
var _custom:Dictionary={}
var _fabric_wings:ShaderMaterial

func custom_paint(base:Color,trim:Color,pattern:int,number:int,polish:int):
    _custom={"finish_type":polish,"accent":trim,"enamel":base,"pattern":pattern,"registration":number>0,"aircraft_type":_kind}
    if number>0:_custom["marking"]=preload("res://career/digits.gd").make(number)
    _apply_paint()
    _apply_fabric()

func _apply_paint():
    if not _paint:return
    for key in _custom:_uniform(key,_custom[key])
    for key in _personal:_uniform(key,_personal[key])
    _uniform("wear",_wear)

const PALETTE:=["000000","253344","717e88","dfded5","95512c","b3373a","2d6392","406554","d4a348"]
const TONES:=["Без слоя","Графит","Сталь","Снег","Медь","Рубин","Лазурь","Хвоя","Янтарь"]
var _glass:ShaderMaterial
var _riders:MeshInstance3D
var _wear:=Vector4.ZERO
var _atlas:SubViewport
var _sign
var _personal:Dictionary={}
var _cloth:Array=[]
var canopy_amount:=0.

func set_wear(amount:Vector4):
    if _wear==amount:return
    var previous:=_wear==Vector4.ZERO
    _wear=amount
    _uniform("wear",amount)
    if _kind==2 and previous!=(_wear==Vector4.ZERO):_apply_fabric()

func _uniform(key:String,value:Variant):
    if _paint:_paint.set_shader_parameter(key,value)
    for mat in _cloth:mat.set_shader_parameter(key,value)

func _apply_fabric():
    if _cloth.is_empty():return
    var on:bool=_custom.get("pattern",0)>0 or _custom.get("registration",false) or _custom.get("finish_type",0)>0 or _wear!=Vector4.ZERO or not _personal.is_empty()
    for piece:MeshInstance3D in _visual.find_children("*","MeshInstance3D",true,false):
        if not piece.mesh:continue
        for i in piece.mesh.get_surface_count():
            var mat:=piece.mesh.surface_get_material(i) as StandardMaterial3D
            if mat and mat.albedo_texture:
                var index:=["res://planes/paint2-0.webp","res://planes/paint2-1.webp","res://planes/paint2-10.webp"].find(mat.albedo_texture.resource_path)
                if index>=0:piece.set_surface_override_material(i,_cloth[index] if on else null)

func _color(value:int)->Color:
    var tone:=Color(PALETTE[value])
    tone.a=1. if value>0 else 0.
    return tone

func personalization(preset:Dictionary,sign_name:String,emblem:int,dirt:float):
    if _parts.is_empty():return
    for part in ["body","tail","wing"]:
        _personal["tone_"+part]=_color(clampi(int(preset.get(part,0)),0,PALETTE.size()-1))
    var label:bool=preset.get("label",false)
    var crest:=clampi(int(preset.get("crest",0)),0,3)
    _personal["callsign"]=label
    _personal["crest"]=crest
    _personal["grime"]=dirt
    if label or crest>0:
        if not is_instance_valid(_atlas):
            _atlas=SubViewport.new()
            _atlas.size=Vector2i(512,224)
            _atlas.disable_3d=true
            _atlas.transparent_bg=true
            _atlas.gui_disable_input=true
            _atlas.render_target_update_mode=SubViewport.UPDATE_DISABLED
            add_child(_atlas)
            _sign=preload("res://career/insignia.gd").new()
            _atlas.add_child(_sign)
            _sign.size=Vector2(_atlas.size)
        _sign.pilot_name=sign_name.to_upper().left(14)
        _sign.emblem=clampi(emblem,0,5)
        _sign.queue_redraw()
        _atlas.render_target_update_mode=SubViewport.UPDATE_ONCE
        _personal["decal"]=_atlas.get_texture()
    var helmet:=clampi(int(preset.get("helmet",1)),1,PALETTE.size()-1)
    if not is_instance_valid(_riders) or _riders.get_meta("tone",-1)!=helmet:_crew(helmet)
    _apply_paint()
    _apply_fabric()

func _crew(helmet:int):
    if is_instance_valid(_riders):_riders.free()
    var kit=preload("res://cockpit/shell.gd").new()
    var mat:=StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo=true
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    mat.roughness=.51
    var jet:=_kind<2
    var shell:=Color(PALETTE[helmet])
    var center:Vector3=[Vector3(0,3.719,-4.535),Vector3(0,3.514,-5.58),Vector3(0,2.607,-.188)][_kind]
    var seal:=Color("111820")
    var suit:=Color("34423a")
    if _kind==2:center.y+=.045
    elif model_id==11:center=Vector3(0.,3.32,-5.66)
    elif model_id==12:center=Vector3(0.,3.41,-5.62)
    for p in [center]:
        kit.ellipsoid(p+Vector3(0,-.309,.04),Vector3(.269,.232,.156),suit,Basis.IDENTITY,10)
        kit.ellipsoid(p,Vector3(.149,.173,.155),shell,Basis.IDENTITY,14)
        kit.ellipsoid(p+Vector3(0,.012,-.066),Vector3(.157,.088,.106),Color("0b1924"),Basis(Vector3.RIGHT,.15),14)
        kit.ellipsoid(p+Vector3(0,-.092,-.088),Vector3(.098,.102,.107),seal)
        kit.tube(p+Vector3(0,-.124,-.161),p+Vector3(.109,-.335,-.148),.024,.019,suit)
        if jet:
            kit.box(p+Vector3(0,-.175,.181),Vector3(.37,.569,.13),seal)
            kit.box(p+Vector3(0,-.036,.143),Vector3(.31,.262,.074),Color("303631"))
        for side in [-1.,1.]:
            kit.ellipsoid(p+Vector3(side*.139,-.004,0),Vector3(.033,.077,.068),seal)
            kit.ellipsoid(p+Vector3(side*.16,-.004,0),Vector3(.022,.058,.056),shell)
            kit.beam(p+Vector3(side*.158,-.149,.033),p+Vector3(side*.086,-.339,-.116),.055,.035,Color("696652"))
    _riders=kit.finished(_visual,"Pilot",mat)
    _riders.set_meta("tone",helmet)

func set_dirty(value:float):
    _personal.grime=value
    _uniform("grime",value)

func split(screen_fraction:float):
    _personal["compare_line"]=screen_fraction
    _uniform("compare_line",screen_fraction)

func canopy(value:float):
    canopy_amount=clampf(value,0.,1.)
    if _glass:_glass.set_shader_parameter("opened",canopy_amount)

func set_quality(tier: int) -> void:
    tier = clampi(tier,0,3)
    if not is_instance_valid(_visual) or _quality == tier or _parts.is_empty():
        return
    _quality = tier
    var shell := ShaderMaterial.new()
    shell.shader = preload("res://planes/airframe.gdshader")
    var basic := "res://planes/paint%d-%d.webp" % [_kind,5 if _kind==2 else 0]
    if Fleet.flanker(model_id):basic="res://planes/paint%d-0.webp"%model_id
    var skin := "res://planes/skin%d.webp" % _kind if tier==3 and _kind<2 and not Fleet.flanker(model_id) else basic
    shell.set_shader_parameter("livery",load(skin))
    shell.set_shader_parameter("fabric",_kind==2)
    if tier>=2 and not Fleet.flanker(model_id):
        shell.set_shader_parameter("finish",load("res://planes/surface%d.webp" % _kind))
        shell.set_shader_parameter("detail",true)
    _paint=shell
    _cloth.clear()
    if _kind==2:
        for i in [0,1,10]:
            var overlay:=ShaderMaterial.new()
            overlay.shader=shell.shader
            overlay.set_shader_parameter("livery",load("res://planes/paint2-%d.webp"%i))
            overlay.set_shader_parameter("fabric",true)
            _cloth.append(overlay)
        _fabric_wings=_cloth[0]
    _apply_paint()
    var glass := ShaderMaterial.new()
    glass.shader = preload("res://planes/canopy.gdshader")
    _glass=glass
    glass.set_shader_parameter("opened",canopy_amount)
    glass.set_shader_parameter("hinge",Vector3(0,3.5,-2.61) if _kind==0 else Vector3(0,3.42,-4.89))
    if Fleet.flanker(model_id):glass.set_shader_parameter("hinge",Vector3(0.,3.1,-4.47))
    if _kind==2:glass.set_shader_parameter("vintage",true)
    if _kind==0:
        glass.set_shader_parameter("glass_tint",Color("ac7c4c"))
    for piece: MeshInstance3D in _visual.find_children("*","MeshInstance3D",true,false):
        if not piece.mesh:continue
        for i in piece.mesh.get_surface_count():
            var orig := piece.mesh.surface_get_material(i) as StandardMaterial3D
            if orig == null: continue
            if orig.albedo_texture and orig.albedo_texture.resource_path==basic:
                piece.set_surface_override_material(i,shell)
            elif _kind==2 and orig.albedo_texture and orig.albedo_texture.resource_path=="res://planes/paint2-0.webp":
                piece.set_surface_override_material(i,_fabric_wings if _custom.get("pattern",0)>0 or _custom.get("registration",false) or _custom.get("finish_type",0)>0 else null)
            elif _kind==2 and orig.albedo_texture and orig.albedo_texture.resource_path=="res://planes/paint2-3.webp":
                piece.set_surface_override_material(i,glass)
            elif _kind<2 and orig.albedo_color.a<.99 and orig.albedo_color.r>.25:
                piece.set_surface_override_material(i,glass)
    _apply_fabric()

func show_slots(distant:=false):
    if not Fleet.jet(model_id) or is_instance_valid(wing):return
    wing=Wing.new()
    wing.setup(model_id,distant)
    _visual.add_child(wing)

func setup(kind: int, simple: bool = false) -> void:
    wing=null
    if is_instance_valid(_visual):
        _visual.free()
    _visual = Node3D.new()
    _visual.name = "Airframe"
    add_child(_visual)
    panel_flaps=Vector2(-1.,-1.)
    aileron_hold=Vector2(2.,2.)
    leg_loss=0
    engine_out=0
    _glow = null
    _prop = null
    _material = null
    _gear = null
    _doors = null
    _paint=null
    _fabric_wings=null
    _cloth.clear()
    _wear=Vector4.ZERO
    _personal.clear()
    _glass=null
    canopy_amount=0.
    if is_instance_valid(_atlas):_atlas.free()
    _atlas=null
    _sign=null
    _riders=null
    _custom.clear()
    model_id = kind
    _kind = Fleet.slot(kind)
    _fleet_model=null
    _parts.clear()
    _quality = -1
    _travel = -1.0
    tyres.reset()
    _wheel_angle = 0.0
    _nose_angle = 0.0
    _tail_angle = 0.0
    if Fleet.flanker(kind):
        if simple:
            _piece(FLANKER_LOD[kind-11],"DistantAircraft").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            return
        _piece(load("res://planes/%dbody.res"%kind),"Body")
        var moving:Node3D=load("res://planes/%dparts.scn"%kind).instantiate()
        _visual.add_child(moving)
        for part in moving.get_children():_parts[String(part.name)]=part
        _gear=_parts.LegN
        _make_glow(Vector3(1.18,2.05,8.16) if kind==11 else Vector3(1.18,1.92,8.13),.365)
        set_flying(false)
        return
    if kind>=3:
        var factory=load("res://sortie/airframe.gd" if kind>=13 else "res://fleet/rotors/model.gd" if Fleet.rotor(kind) else "res://fleet/props/model.gd")
        _fleet_model=factory.new()
        _visual.add_child(_fleet_model)
        _fleet_model.setup(kind)
        return
    if simple:
        _piece(BOT_MODELS[kind], "DistantAircraft").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        return
    _piece(BODY_MODELS[kind], "Body")
    var parts: Node3D = MOVING[kind].instantiate()
    _visual.add_child(parts)
    for part in parts.get_children():
        _parts[String(part.name)] = part
    if kind == 2:
        _prop = _piece(preload("res://planes/2prop.res"), "Propeller")
        _prop.position = HUB
        ground_pose(0.0, false, 0.0)
    else:
        _gear = _piece(DOWN[kind], "Gear")
        _doors = _piece(UP[kind], "GearDoors")
        set_flying(false)
        _make_glow(GLOW_ANCHORS[kind], 0.324 if kind == 0 else 0.369)

func _piece(mesh: Mesh, title: String) -> MeshInstance3D:
    var piece := MeshInstance3D.new()
    piece.name = title
    piece.mesh = mesh
    _visual.add_child(piece)
    return piece

func set_flying(airborne: bool) -> void:
    controls(Vector2.ZERO, 0.0, 0.0, 0.0 if airborne else 1.0)
    ground_pose(0.0, airborne, 0.0)

# All parts share fuselage coordinates and UVs. Rebuild transforms from
# neutral on every update so mid-travel reversals never accumulate drift.
static func _hinge(pivot: Vector3, axis: Vector3, angle: float) -> Transform3D:
    var basis_at_angle := Basis(axis.normalized(), deg_to_rad(angle))
    return Transform3D(basis_at_angle, pivot - basis_at_angle * pivot)

func _deflect(part: String, pivot: Vector3, axis: Vector3, degrees: float) -> void:
    _parts[part].transform = _hinge(pivot, axis, degrees)

func controls(stick: Vector2, rudder: float, flap: float, gear: float) -> void:
    if _fleet_model:
        if not Fleet.rotor(model_id):
            _fleet_model.panel_flaps=panel_flaps
            _fleet_model.aileron_hold=aileron_hold
            if model_id>=13:_fleet_model.leg_loss=leg_loss
        _fleet_stick=stick
        _fleet_yaw=rudder
        if model_id>=13:_fleet_model.deflect(stick,rudder,flap,gear)
        if _fleet_model.has_method("set_flaps"):_fleet_model.set_flaps(flap)
        return
    if _parts.is_empty():
        return
    var pitch := clampf(stick.y, -1.0, 1.0)
    var roll := clampf(stick.x, -1.0, 1.0)
    var yaw := clampf(rudder, -1.0, 1.0)
    var deployment := clampf(flap, 0.0, 1.0)
    if Fleet.flanker(model_id):
        _flanker(pitch,roll,yaw,deployment,gear)
        return
    if _kind == 2:
        _deflect("Elevator", Vector3(0,2.382,2.707), Vector3.RIGHT, -28*pitch)
        _deflect("Rudder", Vector3(0,2.4,2.79), Vector3.UP, 27*yaw)
        _deflect("AileronL", Vector3(-1.667,2.9,-1.23), Vector3(1,-0.078,0), 24*_aileron(0,roll))
        _deflect("AileronR", Vector3(1.667,2.9,-1.23), Vector3(1,0.078,0), -24*_aileron(1,roll))
        return
    for side in [-1, 1]:
        var s := float(side)
        var suffix := "R" if s > 0 else "L"
        var motion:=_aileron(int(s>0.),roll)
        deployment=_angle(int(s>0.),flap)
        # Positive stick Y raises both trailing edges, right stick raises
        # only the right aileron and mixes in differential tail motion.
        var tail := -21*pitch - 6*roll*s
        if _kind == 0:
            _deflect("Elevator"+suffix, Vector3(s*1.8,2.286,7.865), Vector3.RIGHT, tail)
            _deflect("Rudder"+suffix, Vector3(s*1.73,2.98,7.55), Vector3(0,1,0.226), 26*yaw)
            _deflect("Aileron"+suffix, Vector3(s*3.932,2.724,4.391), Vector3(1,-s*0.013,s*0.417), -23*s*motion)
            _deflect("Flap"+suffix, Vector3(s*2.044,2.722,4.391), Vector3.RIGHT, 32*deployment)
        else:
            _deflect("Elevator"+suffix, Vector3(s*2.3,2.24,7.06), Vector3.RIGHT, tail)
            _deflect("Rudder"+suffix, Vector3(s*2.43,2.45,5.78), Vector3(s*0.445,1,0), 17*yaw)
            _deflect("Aileron"+suffix, Vector3(s*4.99,2.39,5.10), Vector3(1,-s*0.02,s*0.16), -24*s*motion)
            _deflect("Flap"+suffix, Vector3(s*3.2,2.31,5.48), Vector3(1,s*0.04,-s*0.22), 30*deployment)
            _deflect("Slat"+suffix, Vector3(s*3.19,2.39,0.65), Vector3(1,-s*0.013,s*1.12), -14*deployment - 5*maxf(0,pitch))
            _deflect("Fore"+suffix, Vector3(s*1.8,2.49,-2.16), Vector3(1,0,s*0.53), -9*pitch - 4*deployment)
    var position_gear := clampf(gear, 0.0, 1.0)
    if position_gear != _travel:
        _travel = position_gear
        _fold_gear()

func _aileron(side:int,value:float)->float:
    return aileron_hold[side] if aileron_hold[side]<=1. else value

func _angle(side:int,value:float)->float:
    return panel_flaps[side] if panel_flaps[side]>=0. else clampf(value,0.,1.)

func _flanker(pitch:float,roll:float,yaw:float,flaps:float,gear:float):
    var first:=model_id==11
    for side in [-1.,1.]:
        var suffix:="L" if side<0. else "R"
        _deflect("Elevator"+suffix,Vector3(side*2.,2.10 if first else 1.93,6.45),Vector3.RIGHT,-pitch*23.-side*roll*5.5)
        _deflect("Rudder"+suffix,Vector3(side*2.045,2.9,5.54 if first else 6.),Vector3.UP,yaw*23.)
        var deployment:=_angle(int(side>0.),flaps)
        var motion:=_aileron(int(side>0.),roll)
        var pivot:=Vector3(side*2.46,2.42,3.04 if first else 3.52)
        _deflect("Flap"+suffix,pivot,Vector3(1.,0.,side*(.43 if first else .282)),deployment*24.-side*motion*18.)
        if first:_deflect("Slat"+suffix,Vector3(side*2.28,2.43,.30),Vector3(1.,0.,side*.72),-deployment*14.-maxf(pitch,0.)*4.)
    var amount:=clampf(gear,0.,1.)
    if amount==_travel:return
    _travel=amount
    var fold:=1.-smoothstep(.06,1.,_travel)
    for code in ["L","R","N"]:
        var node:=_parts["Leg"+code]
        var s:=-1. if code=="L" else 1.
        var hinge:=Vector3(0.,1.94,-3.3) if code=="N" else Vector3(s*1.95,2.08,2.03)
        node.transform=_hinge(hinge,Vector3.RIGHT,fold*(-87. if code=="N" else 91.))
        node.position.y+=fold*.32
        node.visible=amount>.09 and not (leg_loss&(4 if code=="N" else 1 if code=="L" else 2))
        _parts["Wheel"+code].visible=node.visible
    roll_wheels(0.)

func _fold_gear() -> void:
    var eagle := _kind == 0
    var retraction := 1.0 - smoothstep(0.11, 1.0, _travel)
    var closing := 1.0 - smoothstep(0.0, 0.44, _travel)
    var front := Vector3(0,1.8,-3.27) if eagle else Vector3(0,1.985,-3.6)
    _gear.transform = _hinge(front, Vector3.RIGHT, 96.0*retraction)
    _gear.position.y += 0.27*retraction
    _gear.visible = _travel > 0.08 and not (leg_loss&4)
    _doors.visible = _travel < 0.13
    _doors.position.y = smoothstep(0.0, 0.13, _travel)*0.25
    _parts["DoorN"].position.y = 0.36*closing
    _parts["DoorN"].visible = _gear.visible
    _parts["WheelN"].visible = _gear.visible
    for side in [-1, 1]:
        var s := float(side)
        var suffix := "R" if s > 0 else "L"
        var main := Vector3(s*1.15,1.67,2.15) if eagle else Vector3(s*2.12,2.14,2.56)
        var door := Vector3(s*1.29,1.69,1.6) if eagle else Vector3(s*2.44,2.21,1.6)
        var leg: Node3D = _parts["Leg"+suffix]
        leg.transform = _hinge(main, Vector3.RIGHT, 98*retraction)
        leg.position += Vector3(-s*0.3,0.31,0)*retraction
        _deflect("Door"+suffix, door, Vector3.BACK, -s*closing*(36.0 if eagle else 81.0))
        leg.visible = _travel>.08 and not (leg_loss & (1 if s<0. else 2))
        _parts["Door"+suffix].visible = leg.visible
        _parts["Wheel"+suffix].visible = leg.visible
    roll_wheels(0.0)

func wheel_step(dt:float,speed:float,flying:bool,gear:float):
    var distance:=tyres.step(dt,speed,flying,gear)
    if absf(distance)>.0000001:roll_wheels(distance,dt)

func roll_wheels(distance_m: float, dt:=0.) -> void:
    if _fleet_model and _fleet_model.has_method("roll_wheels"):_fleet_model.roll_wheels(distance_m,dt)
    if _parts.is_empty():
        return
    if Fleet.flanker(model_id):
        var first:=model_id==11
        var axle:=Vector3(0,.5115,2.091) if first else Vector3(0,.485,2.084)
        var nose:=Vector3(0,.337,-3.371) if first else Vector3(0,.369,-3.899)
        _wheel_angle=fmod(_wheel_angle-Tyres.angle(distance_m,axle.y,dt),TAU)
        _nose_angle=fmod(_nose_angle-Tyres.angle(distance_m,nose.y,dt),TAU)
        var rotation_at:=_hinge(axle,Vector3.RIGHT,rad_to_deg(_wheel_angle))
        _parts.WheelL.transform=_parts.LegL.transform*rotation_at
        _parts.WheelR.transform=_parts.LegR.transform*rotation_at
        _parts.WheelN.transform=_parts.LegN.transform*_hinge(nose,Vector3.RIGHT,rad_to_deg(_nose_angle))
        return
    var radius := 0.43 if _kind == 0 else (0.488 if _kind == 1 else 0.372)
    _wheel_angle = fmod(_wheel_angle - Tyres.angle(distance_m,radius,dt), TAU)
    if _kind == 2:
        _tail_angle = fmod(_tail_angle - Tyres.angle(distance_m,0.1255,dt), TAU)
        _deflect("TailWheel", Vector3(0,1.3165,2.8605), Vector3.RIGHT, rad_to_deg(_tail_angle))
        _deflect("Wheels", MAIN_AXLE, Vector3.RIGHT, rad_to_deg(_wheel_angle))
        return
    var eagle := _kind == 0
    var axle := Vector3(0,0.43,2.187) if eagle else Vector3(0,0.488,2.571)
    var nose_axle := Vector3(0,0.2495,-3.2155) if eagle else Vector3(0,0.3035,-3.5185)
    _nose_angle = fmod(_nose_angle - Tyres.angle(distance_m,0.2495 if eagle else 0.304,dt), TAU)
    var roll := _hinge(axle, Vector3.RIGHT, rad_to_deg(_wheel_angle))
    _parts["WheelN"].transform = _gear.transform * _hinge(nose_axle, Vector3.RIGHT, rad_to_deg(_nose_angle))
    _parts["WheelL"].transform = _parts["LegL"].transform * roll
    _parts["WheelR"].transform = _parts["LegR"].transform * roll

func ground_pose(speed: float, airborne: bool, pitch: float) -> void:
    if _fleet_model and _fleet_model.has_method("ground_pose"):_fleet_model.ground_pose(speed,airborne,pitch)
    if _kind != 2 or _parts.is_empty():
        return
    # The taildragger rests on the tail wheel and levels as speed builds.
    var angle := 13.34 * (1.0 - smoothstep(2.0, 27.0, speed))
    _visual.transform = _hinge(MAIN_AXLE, Vector3.RIGHT, 0.0 if airborne else maxf(0,angle - maxf(rad_to_deg(pitch),0)))

func animate(delta: float, throttle: float) -> void:
    var power := clampf(throttle, 0.0, 1.0)
    if _fleet_model:
        if Fleet.rotor(model_id):_fleet_model.animate(delta,true,power)
        else:_fleet_model.animate(delta,true,power,_fleet_stick.y,_fleet_stick.x,_fleet_yaw)
        return
    if _prop:
        _prop.rotate_z(delta * (4.0 + power * 33.0))
    if _glow:
        _oscillator = fmod(_oscillator + delta * 44.0, TAU)
        _glow.visible = power > 0.05
        _glow.scale.z = 0.035 + power * power * (2.65 + 0.06 * sin(_oscillator))
        _material.set_shader_parameter("intensity", power * 0.9)

func _jet_vertex(mesh: ImmediateMesh, base: Vector3, r: float, side: int, step: int, depth: float, band: int) -> void:
    var angle := TAU*step/24.
    var rim := Vector3(cos(angle),sin(angle),0)
    mesh.surface_set_uv(Vector2(step/24.,depth))
    mesh.surface_set_uv2(Vector2(float(band),side))
    if band==0:
        mesh.surface_set_normal(Vector3.BACK)
        mesh.surface_add_vertex(base+rim*r*depth)
    else:
        var width := (1.-.57*depth) if band==1 else (.67-.40*depth)
        mesh.surface_set_normal(rim)
        mesh.surface_add_vertex(base+rim*r*width+Vector3.BACK*depth*(1. if band==1 else .79))

func _make_glow(anchor: Vector3, radius: float) -> void:
    # Paired luminous rings and coaxial plumes share a single draw. No lights,
    # full-screen passes or particle emitters. All dimensions in nozzle space.
    var emitter := ImmediateMesh.new()
    _material = ShaderMaterial.new()
    _material.shader = preload("res://planes/glow.gdshader")
    emitter.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_material)
    for side: int in [-1,1]:
        var center := Vector3(anchor.x * side, anchor.y, 0.0)
        for k in 24:
            _jet_vertex(emitter,center,radius,side,k,0.,0)
            _jet_vertex(emitter,center,radius,side,k,1.,0)
            _jet_vertex(emitter,center,radius,side,k+1,1.,0)
            for layer in [1,2]:
                for v in [0,1,2,2,1,3]:
                    _jet_vertex(emitter,center,radius,side,k+(v & 1),float(v >> 1),layer)
    emitter.surface_end()
    _glow = _piece(emitter,"Exhaust")
    _glow.position.z = anchor.z
    _glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _glow.visible = false
