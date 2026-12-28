extends RefCounted
## Low-rate pilot aids, plus mobile flight modes on top of the original solver.
const Fleet=preload("res://fleet/catalog.gd")
const Kit=preload("res://cockpit/shell.gd")
const X:=Vector3.RIGHT
const Y:=Vector3.UP
const Z:=Vector3.BACK
var g
var p
var model
var id:=0
var vector_mode:=false
var vector_power:=0.
var _hovering:=false
var hook_down:=false
var hooked:=false
var chute_open:=false
var chute_spent:=false
var chute_ratio:=0.
var chute:MeshInstance3D
var external:MeshInstance3D
var turret_enabled:=true
var turret_target:Node3D
var turret_dir:=Vector3.ZERO
var _assess:=0.
var _watch:=0.
var _phase:=0.
var _aim:=Vector3.ZERO
var _point_in:=0.
var cursor:=Vector2.ZERO
var approach:Node3D
var _roll_rate:=0.
var _drag:=1.
var _vto_pitch:=0.
var _vto_yaw:=0.
var _vto_roll:=0.

func setup(game):
    g=game
    p=g.player
    id=g.vehicle_id()
    if id>=13:model=g.craft._fleet_model
    if id in [1,11,12]:chute=_build_chute()
    if g.sortie.active.external:external=_build_tanks()
    if id==13:
        _roll_rate=p._profile.roll_rate
        _drag=p._profile.turn_drag
    if g.sortie.current.get("deck",false):
        approach=preload("res://sortie/carrier.gd").new()
        g.world.add_child(approach)
        approach.setup(g)
        hook_down=false
    if g.sortie.current.get("water",false):
        p.air_start(g.kind,Vector3(-24600.,114.,4470.),0.)
        p.gear=0.
        g.gear_down=false
        p.speed=49.
        p.velocity=-p.basis.z*49.
        g.phase="flight"
        g.last_air=true
        g.throttle=.4
        g.altitude=p.position.y-g._ground(p.position)
        g._say("Приводнение  ·  шасси убраны, снижай скорость")

func _metal()->StandardMaterial3D:
    var mat:=StandardMaterial3D.new()
    mat.vertex_color_use_as_albedo=true
    mat.vertex_color_is_srgb=true
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    mat.roughness=.66
    return mat

func _build_tanks()->MeshInstance3D:
    var kit=Kit.new()
    for side in [-1.,1.]:
        var at:Vector3=g.craft.wing.anchors[4 if side<0 else 5]
        if id==13:at.x=side*1.52
        kit.box(at+Y*.25,Vector3(.099,.64,1.32),Color("626d75"))
        kit.ellipsoid(at-Y*.166,Vector3(.308,.318,2.1),Color("818e92"),Basis.IDENTITY,16)
        kit.tube(at-Y*.166-Z*.83,at-Y*.166-Z*.74,.293,.301,Color("d4ae69"),14)
        kit.box(at-Y*.166+Z*1.48,Vector3(.89,.034,.42),Color("6d7f88"))
    return kit.finished(g.craft,"Auxiliary",_metal())

func _build_chute()->MeshInstance3D:
    var kit=Kit.new()
    for i in 20:
        var a:=TAU*i/20.
        var b:=TAU*(i+1)/20.
        var v:=Vector3(cos(a),sin(a),0.)
        var w:=Vector3(cos(b),sin(b),0.)
        kit.beam(Vector3.ZERO,v*2.7+Z*8.,.019,.019,Color("d6ded9"))
        for j in 5:
            var x:=PI*.5*(1.-j/5.5)
            var y:=PI*.5*(1.-(j+1.)/5.5)
            var zz:=Z*(8.+cos(x)*2.12)
            var end:=Z*(8.+cos(y)*2.12)
            kit.quad(zz+v*sin(x)*2.7,zz+w*sin(x)*2.7,end+w*sin(y)*2.7,end+v*sin(y)*2.7,
                Color("c04d22") if i%4 in [0,1] else Color("dbcab3"))
    var part:=kit.finished(g.craft,"Drogue",_metal())
    part.position=Vector3(0.,2.34,8.36)
    part.hide()
    return part

func action(key:String)->bool:
    match key:
        "wing":
            if id==13:
                model.manual_sweep=posmod(model.manual_sweep+2,3)-1
                g._say("Крыло   /   "+["Автомат","Развёрнуто","Стреловидное"][model.manual_sweep+1])
        "hook":
            if id==13 and not hooked:
                hook_down=not hook_down
                model.catching=hook_down
                g._say("Гак выпущен" if hook_down else "Гак убран")
        "vector":
            if id!=14:return false
            if g.phase=="taxi" or p.speed>99. or not vector_mode and p.airborne and p.basis.y.y<.65:
                g._say("Як-38   /   выровняйся, скорость до 350 км/ч")
            elif vector_mode and p.airborne and p.speed<45. and g.altitude<65.:
                g._say("Перед переходом набери 65 м или разгонись")
            else:
                vector_mode=not vector_mode
                if vector_mode:
                    _vto_pitch=p.pitch
                    _vto_roll=p.roll
                    _vto_yaw=p.heading
                    g._say("Висение   ·   62% удержание   /   выше — набор")
                else:g._say("Переход в горизонтальный полёт")
        "chute":
            if chute_open:
                chute_open=false
                g._say("Парашют сброшен")
            elif not chute or chute_spent:g._say("Парашют недоступен")
            elif p.airborne or p.speed<12.:g._say("Раскрывай после касания на скорости от 44 км/ч")
            else:
                chute_open=true
                chute_spent=true
                g.sound.cue("select")
                g._say("Тормозной парашют выпущен")
        "turret":
            if id!=15:return false
            turret_enabled=not turret_enabled
            turret_target=null
        _:return false
    return true

func designate(at:Vector2):
    if not g.sortie.active.point or not p.airborne or p.is_rotor() or g.distance_mode>2:return
    var camera:Camera3D=g.camera
    var screen:Vector2=at/g.hud.size*Vector2(camera.get_viewport().size)
    var ray:=camera.project_ray_normal(screen)
    if -p.basis.z.dot(ray)<.4:return
    _aim=ray.normalized()
    _point_in=12.
    cursor=at

func steer(dt:float,v:Vector2)->Vector2:
    if _point_in<=0.:return v
    if v.length_squared()>.08 or not p.airborne or vector_mode or g.distance_mode>2 or g.hud.looking:
        _point_in=0.
        return v
    _point_in=maxf(0.,_point_in-dt)
    var local:Vector3=p.basis.transposed()*_aim
    var flat:=Vector2(_aim.x,_aim.z).normalized()
    var yaw_err:=wrapf(atan2(flat.x,-flat.y)-p.heading,-PI,PI)
    var tilt:=clampf(yaw_err*2.12,-1.06,1.06)
    var vertical:=clampf(local.y*2.51+.16*(1.-p.basis.y.y),-.81,.92)
    if absf(yaw_err)<.021 and absf(local.y)<.022 and absf(p.roll)<.05:_point_in=0.
    return Vector2(clampf((tilt-p.roll)*1.21,-.9,.9),vertical)

func _vertical(dt:float,stick:Vector2,turn:float,brake:bool)->bool:
    vector_power=move_toward(vector_power,1. if vector_mode else 0.,dt*.89)
    model.vector=vector_power
    if not vector_mode and not _hovering:return false
    if vector_mode and vector_power<.22 and not _hovering:return false
    if not p.airborne and not vector_mode:
        _hovering=false
        return false
    var surface:float=g._ground(p.position)
    var gain:=1.-exp(-dt*3.1)
    if not _hovering:
        _vto_pitch=p.pitch
        _vto_roll=p.roll
        _vto_yaw=p.heading
    _hovering=true
    p.engine=lerpf(p.engine,minf(p.engine_ceiling,g.throttle) if p.fuel_power else .0,gain)
    p.brushed=false
    p.stalled=false
    _vto_pitch=lerpf(_vto_pitch,stick.y*.276 if vector_mode else .055,gain)
    _vto_roll=lerpf(_vto_roll,stick.x*.41,gain)
    _vto_yaw=fposmod(_vto_yaw+(turn*.9+_vto_roll*.42)*dt,TAU)
    var heading:=Basis(Vector3.DOWN,_vto_yaw)
    var move:Vector3=p.velocity
    var vertical:=move.y
    move.y=0.
    var drift:=heading*Vector3(stick.x*18.,0.,stick.y*50.)
    if brake:drift=Vector3.ZERO
    if vector_mode:
        move=move.lerp(drift,1.-exp(-dt*(.92 if brake else .44)))
        var want:=clampf((p.engine*vector_power-.62)*32.,-16.,14.)
        vertical=move_toward(vertical,want,dt*11.)
    else:
        move+=-heading.z*(12.+p.engine*12.)*dt
        vertical=lerpf(vertical,-3.15 if move.length()<41. else 1.1,gain)
    if p.airborne and not vector_mode and (move.length()>=p.takeoff_speed*1.16 or p.engine<.08):
        _hovering=false
        p._path=heading
        p._incidence=.07
        p.speed=move.length()
        p.velocity=move+Y*vertical
        return false
    if not p.airborne:
        if vertical>.08:
            p.airborne=true
            p.position.y=surface+.095
        else:
            vertical=0.
            move=Vector3.ZERO
    p.velocity=move+Y*vertical
    p.position+=p.velocity*dt
    surface=g._ground(p.position)
    if p.position.y<=surface:
        if p.airborne and (vertical< -6.5 or p.gear<.92 or surface<=-11.99):
            p.crashed=true
        p.position.y=surface
        p.airborne=false
        p.velocity=Vector3.ZERO
    p.pitch=_vto_pitch if p.airborne else .0
    p.roll=_vto_roll if p.airborne else .0
    p.heading=_vto_yaw
    p._path=heading
    p._last_ground=surface
    p.basis=heading*Basis(X,p.pitch)*Basis(-Z,p.roll)
    p.speed=p.velocity.length()
    return true

func drive_step(dt:float,stick:Vector2,turn:float,brake:bool)->bool:
    if id==13:
        p._profile.roll_rate=_roll_rate*lerpf(1.,.72,model.sweep)
        p._profile.turn_drag=_drag*lerpf(1.,1.21,model.sweep)
        p.sweep_bonus=model.sweep
        if hooked and not p.airborne:
            p.speed=move_toward(p.speed,0.,dt*35.)
            g.throttle=0.
    if id==14:return _vertical(dt,stick,turn,brake)
    if chute:
        if p.airborne or p.speed<4. or g.throttle>.67:chute_open=false
        chute_ratio=move_toward(chute_ratio,1. if chute_open else 0.,dt*(1.9 if chute_open else 3.))
        if chute_ratio>.02:
            chute.scale=Vector3(chute_ratio,chute_ratio,lerpf(.18,1.,chute_ratio))
            chute.show()
            p.speed=move_toward(p.speed,0.,dt*clampf(p.speed*.265,1.,23.)*chute_ratio)
        else:chute.hide()
    return false

func tick(dt:float):
    if approach:approach.tick(dt,self)
    if id==15:_turret(dt)
    if _point_in>0.:
        var target:Vector3=g.camera.global_position+_aim*500.
        if not g.camera.is_position_behind(target):
            cursor=g.camera.unproject_position(target)/Vector2(g.camera.get_viewport().size)*g.hud.size

func _turret(dt:float):
    if not g.traffic or not p.airborne or not turret_enabled or g.phase!="flight":
        turret_target=null
        model.aim(0.,0.)
        return
    _assess-=dt
    var level:int=g.sortie.active.skills[2]
    if _assess<=0.:
        _assess=.33
        var distance:=430.+level*76.
        turret_target=null
        for other in g.traffic.bots:
            if not other.visible or other.get_meta("team",1)==0 or other.get_meta("round_hp",3)<=0:continue
            var point:Vector3=p.to_local(other.position)
            if point.z<.1 or point.y<-.12*point.length() or point.length()>distance:continue
            turret_target=other
            distance=point.length()
    _watch=maxf(0.,_watch-dt)
    if not is_instance_valid(turret_target) or not turret_target.visible:return
    var delta:Vector3=turret_target.position-g.pulses.turret_at()
    var local:Vector3=p.basis.transposed()*delta.normalized()
    model.aim(atan2(local.x,local.z),-asin(clampf(local.y,-1.,1.)))
    if _watch<=0. and not g.pulses.held:
        _watch=.36-level*.036
        _phase+=1.75
        var error:float=(.028-.006*level)*delta.length()
        g.pulses.turret((delta+p.basis.x*sin(_phase)*error).normalized())
