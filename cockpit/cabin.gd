extends Node3D
## First person cockpit in the flight camera's space. Instances are built only
## when the pilot enters the cabin, with no second 3D camera or shadow pass.
const Deck=preload("res://cockpit/types.gd")
const Kit=preload("res://cockpit/shell.gd")
const Structure=preload("res://cockpit/structure.gd")
const Instruments=preload("res://cockpit/dashboard.gd")
const EYES:=[Vector3(0,3.546,-4.16),Vector3(0,3.395,-4.682),Vector3(0,2.52,-.65)]

const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
const DARK:=Color("161d23")
const CLOTH:=Color("343e39")
const CUFF:=Color("232728")
const GLOVE:=Color("39372f")
const PAD:=Color("57564e")
const LEATHER:=Color("242627")
var game
var type_id:=0
var exterior
var enabled:=false
var load_factor:=1.
var fatigue:=0.
var _shell:ShaderMaterial
var _glass:ShaderMaterial
var _screen:StandardMaterial3D
var display:SubViewport
var gauges
var stick:MeshInstance3D
var lever:MeshInstance3D
var feet:Array[MeshInstance3D]=[]
var _breath:AudioStreamPlayer
var _sun:DirectionalLight3D
var _sway:=Vector3.ZERO
var _lean:=Vector3.ZERO
var _last:=Vector3.ZERO
var _tier:=-1
var _phase:=0.
var _until:=0.
var _last_air:=false
var _impact:=0.
var _night:=0.
var _origin:=Vector3.ZERO
var _weather:=Vector4.ZERO

func setup(g):
    game=g
    visible=false
    _sun=game.world.get_node_or_null("Sun") as DirectionalLight3D
    type_id=Deck.frame(game)
    _origin=Deck.EYES[type_id]
    if g.get("sortie"):
        exterior=preload("res://cockpit/exterior.gd").new()
        exterior.bind(g)
    name="FlightDeck"
    set_process(false)

func eye()->Vector3:
    var seat:=_origin+_sway+_seat()
    if is_instance_valid(exterior):
        # Lean out from under the headrest, without sliding the cockpit.
        var yaw:float=game.looking.x
        var strength:=smoothstep(.72,1.98,absf(yaw))
        seat+=Vector3(-.285*clampf(sin(yaw)*1.75,-1.,1.),.173,-.062)*strength
    return seat

func active(on:bool):
    if enabled==on:return
    enabled=on
    visible=on
    if is_instance_valid(exterior) and not on:exterior.hide()
    if is_instance_valid(game.craft):game.craft.visible=not on
    if on:
        _focus=0.
        _touching=false
        _hold=0.
        if not display:_build()
        _last=game.player.velocity
        _last_air=game.player.airborne
        _until=0.
        _phase=0.
        load_factor=1.
        fatigue=0.
        _impact=0.
        _sway=Vector3.ZERO
        _lean=Vector3.ZERO
        _breath.play()
        set_process(true)
    else:
        _breath.stop()
        display.render_target_update_mode=SubViewport.UPDATE_DISABLED
        set_process(false)

func _process(_dt):
    if enabled and _breath:
        var pause:bool=game.paused or game.phase in ["menu","end"]
        if _breath.stream_paused!=pause:_breath.stream_paused=pause

func _build():
    _shell=ShaderMaterial.new()
    _shell.shader=preload("res://cockpit/shell.gdshader")
    _shell.set_shader_parameter("accent",Color(Deck.INK[type_id]))
    Structure.new().create(game,self,_shell)
    _glazing()
    _panel()
    _controls()
    if game.get("up")!=null:_board_label()
    _audio()

func _glazing():
    _glass=ShaderMaterial.new()
    _glass.shader=preload("res://cockpit/glazing.gdshader")
    _glass.set_shader_parameter("tint",[Color("b8e3f7"),Color("a4c8ee"),Color("ede7cb")][game.kind])
    _glass.render_priority=4
    var shell:=MeshInstance3D.new()
    shell.name="Glazing"
    var dome:=SphereMesh.new()
    dome.radius=1.6
    dome.height=3.2
    dome.radial_segments=24
    dome.rings=12
    shell.mesh=dome
    shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    shell.material_override=_glass
    add_child(shell)

func _panel():
    display=SubViewport.new()
    display.name="Instruments"
    display.disable_3d=true
    display.gui_disable_input=true
    display.render_target_update_mode=SubViewport.UPDATE_DISABLED
    display.size=Vector2i(832,241)
    add_child(display)
    gauges=Instruments.new()
    gauges.game=game
    gauges.cabin=self
    display.add_child(gauges)
    gauges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _screen=StandardMaterial3D.new()
    _screen.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    _screen.disable_fog=true
    _screen.albedo_texture=display.get_texture()
    _screen.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
    var inst:=MeshInstance3D.new()
    inst.name="Dashboard"
    var quad:=QuadMesh.new()
    quad.size=Vector2(Structure.WIDTH,Structure.HEIGHT)
    inst.mesh=quad
    inst.rotation.x=Structure.ANGLE
    inst.position=Structure.ORIGIN
    inst.material_override=_screen
    inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(inst)

func _controls():
    var kit=Kit.new()
    kit.tube(Vector3.ZERO,Y*.235,.022,.015,Structure.IRON,10)
    kit.tube(Y*.17,Y*.212,.036,.027,DARK)
    kit.tube(Y*.213,Y*.345,.027,.029,Structure.BLACK,12)
    kit.ellipsoid(Y*.342,Vector3(.043,.047,.034),CUFF,Basis(X,-.1),12)
    kit.tube(Vector3(-.016,.356,.025),Vector3(-.016,.36,.038),.011,.010,Structure.IRON)
    kit.tube(Vector3(.013,.353,.028),Vector3(.013,.355,.037),.013,.011,Structure.ORANGE)
    Deck.grip(type_id,kit)
    _glove(kit,1,Vector3(0,.271,0))
    stick=kit.finished(self,"ControlColumn",_shell)
    stick.position=Vector3(.081,-.663,-.432)
    kit=Kit.new()
    kit.box(Vector3(0,.044,0),Vector3(.027,.09,.028),Structure.IRON)
    kit.tube(Vector3(-.074,.095,0),Vector3(.071,.095,0),.029,.026,DARK,10)
    kit.tube(Vector3(.067,.095,0),Vector3(.076,.095,0),.027,.023,Structure.ORANGE,10)
    Deck.power(type_id,kit)
    _glove(kit,-1,Vector3(0,.094,0))
    lever=kit.finished(self,"PowerLever",_shell)
    lever.position=Vector3(-.442,-.329,-.312)
    for side in [-1,1]:
        kit=Kit.new()
        kit.box(Vector3.ZERO,Vector3(.153,.216,.035),Structure.IRON,Basis(X,-.32))
        for j in 6:
            kit.box(Vector3(0,-.074+j*.03,.049-j*.01),Vector3(.155,.012,.014),DARK,Basis(X,-.32))
        kit.tube(Y*.023,Vector3(0,.119,-.029),.053,.052,LEATHER,9)
        kit.ellipsoid(Vector3(0,.018,.105),Vector3(.064,.092,.13),DARK,Basis(X,.15),10)
        kit.ellipsoid(Vector3(0,.035,.067),Vector3(.059,.086,.091),LEATHER,Basis(X,.10),10)
        for j in 4:
            kit.tube(Vector3(-.033,.061,.101+.02*j),Vector3(.032,.067,.088+.02*j),.006,.005,PAD,5)
        var pedal:MeshInstance3D=kit.finished(self,"PedalL" if side<0 else "PedalR",_shell)
        pedal.position=Vector3(side*.169,-.773,-.536)
        feet.append(pedal)

func _glove(kit,side:int,at:Vector3):
    var right:=side>0
    var wrist:=at+(Vector3(.064,-.045,.074) if right else Vector3(.028,-.033,.085))
    var elbow:=wrist+(Vector3(.159,-.164,.303) if right else Vector3(.138,-.268,.294))
    var axis:=(elbow-wrist).normalized()
    var perp:=axis.cross(X).normalized()
    # Draped fabric, zipper tape and alternating seams around the sleeve.
    kit.tube(wrist,elbow,.046,.078,CLOTH,12)
    for i in 7:
        var a:=wrist.lerp(elbow,.24+.11*i)
        var r:=.057+.0034*i
        kit.tube(a-axis*.015,a+axis*.008,r*.96,r*1.04,CLOTH.lightened(.025),11,false)
        kit.tube(a+axis*.008,a+axis*.015,r*1.04,r*.937,CLOTH.darkened(.11),11,false)
    kit.tube(wrist+perp*.052,elbow+perp*.078,.004,.006,CUFF,5)
    kit.tube(wrist,wrist+axis*.074,.047,.058,CUFF,12)
    kit.tube(wrist+axis*.042,wrist+axis*.053,.059,.059,PAD,12,false)
    if right:
        # Thumb crosses the rear of the grip. Fingertips return around its front.
        kit.ellipsoid(at+Vector3(.041,-.003,.022),Vector3(.041,.062,.047),GLOVE,Basis(Z,.24),12)
        kit.ellipsoid(at+Vector3(.056,.002,.033),Vector3(.032,.047,.043),PAD,Basis(Z,.18),10)
        for i in 4:
            var h:=.037-i*.023
            var a:=at+Vector3(.052,h,.006)
            var b:=at+Vector3(.031,h+.001,-.034)
            var e:=at+Vector3(-.004,h-.001,-.042)
            var f:=at+Vector3(-.033,h-.002,-.018)
            _digit(kit,a,b,e,f,.0128-i*.00047)
        _digit(kit,at+Vector3(.048,.011,.036),at+Vector3(.021,.043,.045),at+Vector3(-.011,.054,.039),at+Vector3(-.024,.056,.025),.017)
    else:
        kit.ellipsoid(at+Vector3(.006,.031,.023),Vector3(.062,.035,.063),GLOVE,Basis(X,-.18),12)
        kit.ellipsoid(at+Vector3(.009,.058,.021),Vector3(.042,.013,.046),PAD,Basis(X,-.18),10)
        for i in 4:
            var off:=.038-i*.025
            var a:=at+Vector3(off,.037,.011)
            var b:=at+Vector3(off,.034,-.023)
            var e:=at+Vector3(off,.004,-.043)
            var f:=at+Vector3(off,-.023,-.031)
            _digit(kit,a,b,e,f,.014-i*.0006)
        _digit(kit,at+Vector3(.024,.024,.051),at+Vector3(.044,.018,.034),at+Vector3(.047,-.009,.034),at+Vector3(.045,-.027,.015),.017)

func _digit(kit,a:Vector3,b:Vector3,d:Vector3,e:Vector3,r:float):
    kit.tube(a,b,r*1.06,r,GLOVE,8,false)
    kit.ellipsoid(b,Vector3.ONE*r*1.12,PAD)
    kit.tube(b,d,r,r*.94,LEATHER,8,false)
    kit.ellipsoid(d,Vector3.ONE*r,GLOVE)
    kit.tube(d,e,r*.91,r*.81,LEATHER,8,false)
    kit.ellipsoid(e,Vector3.ONE*r*.83,CUFF)

static var _mask_loop:AudioStreamWAV
static func mask_loop()->AudioStreamWAV:
    if _mask_loop:return _mask_loop
    var stream:=AudioStreamWAV.new()
    stream.mix_rate=11025
    stream.format=AudioStreamWAV.FORMAT_16_BITS
    stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
    stream.loop_end=stream.mix_rate*4
    var bytes:=PackedByteArray()
    # Godot 4.7.2 can read the sample at loop_end when a mix block crosses it.
    bytes.resize(2*(stream.loop_end+1))
    var noise:=RandomNumberGenerator.new()
    noise.seed=773
    var hiss:=0.
    var base:=0.
    for i in stream.loop_end:
        var t:=float(i)/stream.mix_rate
        var strength:=pow(maxf(0.,sin(t*PI/1.49)),1.9) if t<1.49 else .78*pow(maxf(0.,sin((t-1.82)*PI/2.06)),1.4)
        hiss=lerpf(hiss,noise.randf_range(-1.,1.),.29 if t<1.49 else .19)
        base=lerpf(base,hiss,.066)
        bytes.encode_s16(i*2,roundi(clampf(27000.*(hiss-base)*strength,-32767.,32767.)))
    bytes.encode_s16(stream.loop_end*2,bytes.decode_s16(0))
    stream.data=bytes
    _mask_loop=stream
    return stream

func _audio():
    _breath=AudioStreamPlayer.new()
    _breath.name="Mask"
    var stream:=mask_loop()
    _breath.stream=stream
    _breath.volume_db=-28.
    var sound=game.get("sound")
    if is_instance_valid(sound) and sound.get("_buses")!=null and sound._buses.size()>4:
        _breath.bus=sound._buses[4]
    add_child(_breath)

func _motion(dt:float):
    var p=game.player
    var force:Vector3=(p.velocity-_last)/maxf(dt,.001)
    _last=p.velocity
    var load_g:float=clampf((force.dot(p.basis.y)+9.81*p.basis.y.y)/9.81,-7.,10.) if p.airborne else 1.
    load_factor=lerpf(load_factor,load_g,1.-exp(-dt*5.))
    var strain:=maxf(smoothstep(3.2,6.6,load_factor),smoothstep(1.9,5.,-load_factor))
    if game.get("sortie") and game.sortie.live:strain*=1.-.145*game.sortie.active.skills[0]
    fatigue=lerpf(fatigue,strain,1.-exp(-dt*(1.9 if strain>fatigue else 1.2)))
    _breath.pitch_scale=1.+fatigue*.72
    _breath.volume_db=-27.+fatigue*8.
    if _last_air and not p.airborne:_impact=.024
    _last_air=p.airborne
    _impact*=exp(-dt*6.)
    _phase+=dt
    var amplitude:float=.0008+.0023*p.engine+(.0032 if p.stalled else 0.)+minf(.005,p.speed*.00009 if not p.airborne else 0.)
    var vib:=amplitude*sin(57.*_phase)+_impact*sin(_phase*41.)
    var lean:float=-clampf(force.dot(p.basis.x)*.0018,-.028,.028)
    var target:=Vector3(lean,-clampf((load_factor-1.)*.006,-.025,.036)+.005*sin(_phase*1.57),-.012*game.sticks.y)
    _lean=_lean.lerp(target,1.-exp(-dt*7.))
    var mobile=game.up.get("mobile") if game.get("up")!=null else null
    if mobile and mobile.prefs.get("reduced",false):
        _sway=_lean*.12*(settings.get("movement",100)*.01)
    else:
        _sway=(_lean+Vector3.UP*vib)*(settings.get("movement",100)*.01)
    _glass.set_shader_parameter("stress",fatigue)
    var climate=game.get("weather")
    var blend:=1.-exp(-dt*.95)
    var rain=game.get("climate")
    _weather.x=lerpf(_weather.x,(float(rain.rain_factor) if is_instance_valid(rain) and rain.get("rain_factor")!=null else 1.) if climate in [6,7] else 0.,blend)
    _weather.y=lerpf(_weather.y,1. if climate==8 else 0.,blend)
    _weather.w=clampf(float(p.speed)/255.,0.,1.)
    _weather.z=fposmod(_weather.z+dt*(.31+_weather.w*.91),1.)
    _glass.set_shader_parameter("weather",_weather)

func tick(dt:float):
    if not enabled:return
    dt=minf(dt,.1)
    var p=game.player
    var camera:Camera3D=game.camera
    _panel_focus(dt,camera)
    # Cancel head rotation only. Coaming stays bolted to aircraft under free look.
    basis=(camera.global_basis.inverse()*p.global_basis).orthonormalized()
    position=basis*(_origin-eye())
    if is_instance_valid(exterior):exterior.sync(basis.z.z<.79)
    stick.rotation=Vector3(-game.sticks.y*.245,0,-game.sticks.x*.31)
    lever.position.z=-.307-game.throttle*.111
    if Deck.Fleet.rotor(type_id):
        lever.rotation.x=-.37*game.throttle
        lever.position.y=-.377+game.throttle*.087
    for i in 2:
        var amount:float=game.pedals*(-1. if i==0 else 1.)
        feet[i].position.z=-.53-amount*.066
        feet[i].rotation.x=-amount*.17
    _motion(dt)
    _until-=dt
    var tier:=clampi(int(game.effective_quality),0,3)
    if _tier!=tier:
        _tier=tier
        display.size=[Vector2i(768,223),Vector2i(960,278),Vector2i(1200,348),Vector2i(1440,418)][tier]
        _glass.set_shader_parameter("tier",tier)
        _until=0.
    if _until<=0.:
        _until=1./[12.,18.,24.,30.][tier]
        var light_dir:=Vector3(.4,.6,.4)
        if _sun:
            light_dir=_sun.global_basis.z
            _night=1.-smoothstep(.2,1.30,_sun.light_energy)
        _shell.set_shader_parameter("sun",light_dir)
        _shell.set_shader_parameter("blacklight",_night)
        _glass.set_shader_parameter("sun",light_dir)
        _glass.set_shader_parameter("night",_night)
        var brightness:=lerpf(1.,settings.get("dimmer",85)*.01,_night)
        _screen.albedo_color=Color.WHITE*clampf((.84+.16*_adapt)*brightness,.26,1.)
        _screen.albedo_color.a=1.
        _shell.set_shader_parameter("adapt",_adapt)
        _board_text()
        gauges.refresh()
        # Two discrete telltales in the dashboard brow. The status colours are
        # emitted by the existing batch, without extra point lights.
        var left:=Vector3(.06,.13,.10)
        var right:=Vector3(.10,.12,.14)
        if p.gear>.98:left=Vector3(.19,.89,.53)
        elif p.gear>.01:left=Vector3(.97,.64,.19)
        if gauges.data.fuel<.2:right=Vector3(.98,.65,.23)
        if p.stalled or gauges.data.low:right=Vector3(1.,.18,.07)*(.74+.26*sin(_phase*8.))
        _shell.set_shader_parameter("status_left",left)
        _shell.set_shader_parameter("status_right",right)
        display.render_target_update_mode=SubViewport.UPDATE_ONCE

# Body-relative seat and sun blind. FOV easing is independent of the external lens.
var offline:=0
var settings:Dictionary={}
var chrono:=0.
var lap:=-1.
var running:=false
var _hold:=0.
var _at:=Vector2.ZERO
var _touching:=false
var _focus:=0.
var _adapt:=0.
var _board:Label3D
var _visor_angle:=0.
var canopy:=0.

func _seat()->Vector3:
    return Vector3(settings.get("side%d"%game.kind,0),settings.get("height%d"%game.kind,0),0)*.01

func _board_label():
    # Paint the kneeboard into the fixed frame. Only its text changes.
    _board=Label3D.new()
    _board.font=preload("res://fonts/NotoSansDisplay.ttf")
    _board.font_size=28
    _board.pixel_size=.00058
    _board.outline_size=0
    _board.modulate=Color("bbecd4")
    _board.shaded=false
    _board.width=308
    _board.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    _board.rotation.x=-1.24
    _board.position=Vector3(-.21,-.37,-.235)+_board.basis.z*.011
    _board.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_board)

func _board_text():
    if not is_instance_valid(_board):return
    _board.visible=settings.get("board",true) and basis.z.y<-.21
    if not _board.visible:return
    var d=game.get("director")
    var story=game.up.get("story")
    var label:String=(game.vehicle_name() if game.has_method("vehicle_name") else game.NAMES[game.kind])+"\n"+game.Registry.NAMES[game.region]
    if d:label="ЭТАП %02d / %02d\n%s"%[d.index+1,d.ops.size(),d.instruction.left(81)]
    elif story and is_instance_valid(story.get("_north")):
        label=story._north._info.left(24)+"\n"+story._north._prompt.left(55)
    elif game.trial:label="СЛАЛОМ\nВОРОТА   %d / %d"%[game.trial.passed,game.trial.total]
    elif game.range_mode:label="БАЗЫ\nОЧКИ   %02d"%game.score
    elif not game.free_flight:label="РАУНД\nОЧКИ   %02d"%game.score
    elif game.expedition:label="ЗАДАНИЕ\n"+game.expedition.progress().left(64)
    elif game.nav_points.size()>0:label="МАРШРУТ\nТОЧКА   %d / %d"%[mini(game.nav.cursor+1,game.nav_points.size()),game.nav_points.size()]
    if lap>=0.:label+="\nОТСЕЧКА  "+elapsed(lap)
    if _board.text!=label:_board.text=label

static func elapsed(sec:float)->String:
    return "%02d:%02d.%d"%[int(sec/60.)%100,int(sec)%60,int(sec*10.)%10]

func _panel_focus(dt:float,cam:Camera3D):
    # Share the HUD orbit gesture: a drag always pans, only a steady hold
    # inside the projected display engages the close-up.
    var h=game.get("hud")
    if is_instance_valid(h) and h.looking:
        var p:Vector2=h._last_look
        if not _touching:
            _touching=true
            _at=p
            # Geometry is in the 3D viewport. The HUD is in logical units.
            # Build the ray from this physics frame, not the last rendered camera.
            var half:Vector2=h.size*.5
            var uv:Vector2=(p-half)*(tan(deg_to_rad(cam.fov)*.5)/maxf(1.,half.y))
            var ray:Vector3=game.player.global_basis.inverse()*cam.global_basis*Vector3(uv.x,-uv.y,-1.).normalized()
            var b:=Basis(X,Structure.ANGLE)
            var pt=Plane(b.z,Structure.ORIGIN).intersects_ray(eye()-_origin,ray)
            var hit:=false
            if pt!=null:
                var loc:Vector3=b.inverse()*(pt-Structure.ORIGIN)
                hit=absf(loc.x)<Structure.WIDTH*.5 and absf(loc.y)<Structure.HEIGHT*.5
            _hold=0. if hit else -1.
        if _at.distance_to(p)>14.:_hold=-1.
        if _hold>=0.:_hold+=dt
    else:
        _touching=false
        _hold=0.
    _focus=lerpf(_focus,1. if _hold>.24 else 0.,1.-exp(-14.*dt))
    var normal:float=settings.get("fov%d"%game.kind,70.)
    if game.get("sortie") and game.sortie.live:
        normal=lerpf(normal,minf(normal,44.),smoothstep(0.,1.,game.sortie.live.checklist.blend))
    cam.fov=lerpf(normal,minf(40.,normal*.68),_focus)
    if _focus>.002:
        var desired:Basis=game.player.global_basis*Basis.looking_at(Structure.ORIGIN-_seat(),Y)
        cam.global_basis=cam.global_basis.slerp(desired,_focus).orthonormalized()
    var down:=smoothstep(.10,.51,-(game.player.global_basis.inverse()*-cam.global_basis.z).y)
    _adapt=lerpf(_adapt,down,1.-exp(-dt*3.1))
    _visor_angle=move_toward(_visor_angle,1. if settings.get("visor",false) else 0.,dt*2.7)
    _glass.set_shader_parameter("visor",smoothstep(0.,1.,_visor_angle))
    _glass.set_shader_parameter("open_amount",canopy)
