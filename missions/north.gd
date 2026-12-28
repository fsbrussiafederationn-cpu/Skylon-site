extends Node3D
## Six flight chapters and three emergency operations. Distances are world
## metres. Flight conditions, visibility and collision checks use the live map.
const Props=preload("res://missions/arctic_props.gd")
const Markers=preload("res://missions/markers.gd")
const Journal=preload("res://missions/journal.gd")
const Registry=preload("res://maps/registry.gd")
const CAMP=[Vector3(-4330,0,570),Vector3(7900,0,9390)]
const TARGET=[Vector3(-4400,0,340),Vector3(-373,-12,-6400),Vector3(7870,0,8790)]
const TRACES=[Vector3(-300,-9,-4660),Vector3(-300,-9,-6430),Vector3(-290,-9,-8280)]
const SKY=Color("82ddf4")
const ORANGE=Color("ffcc83")
const LIME=Color("9ce6b8")
var g
var prefs:Dictionary
var code:=0
var town:=0
var elapsed:=0.
var _props:Props
var _raft:Node3D
var _subject:Node3D
var _vehicle:Node3D
var _fire:Node3D
var _flash:Node3D
var _drop:Markers
var _flight:Node3D
var _chart:Texture2D
var _map_window:=Rect2()
var _goal:Vector3
var _capture:=false
var _last_photo:=-20.
var _last_scan:=0.
var _clues:=0
var _beacons:Array[Vector3]=[]
var _pin:Vector3
var _last_goal:=0.
var _observed:Dictionary={}
var _false_mark:=false
var _confirmed:=false
var _call:=-1.
var _boarding:=-1.
var _stage:=0
var _submitted:=false
var _path:PackedVector3Array=[]
var _finished:=false
var _prompt:=""
var _info:=""
var _follow:=false
var _mini:=true
var _active:=true
var _held:Dictionary={}
var _brief:=""
var _until:=0.
var _village:Vector3
var _last_nav:=0
var _radius:=1590.
var _focus:Vector2
var _center:Vector2
var _ray_counter:=0.
var _visible:=false
var _subject_on_board:=false

class InputPad extends Node:
    # Parent HUD uses root viewport input; the mission scene itself sits
    # inside a SubViewport which intentionally does not forward touches.
    var scene
    func _input(e):
        if not is_instance_valid(scene) or not scene._active:return
        var game=scene.g
        if game.paused or game.hidden_ui or game.phase not in ["flight","runway"] or game.starting:return
        if not (e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT) or e is InputEventScreenDrag or e is InputEventMouseMotion):return
        var id:int=-1 if e is InputEventMouse else e.index
        if scene._held.has(id):
            if (e is InputEventScreenTouch or e is InputEventMouseButton) and not e.pressed:scene._held.erase(id)
            get_viewport().set_input_as_handled()
            return
        if (e is InputEventScreenTouch or e is InputEventMouseButton) and e.pressed:
            var h=game.hud
            var p:Vector2=h.get_global_transform_with_canvas().affine_inverse()*e.position
            for key in ["tag","flare"]:
                if scene.label(key)!="" and h._buttons[key].has_point(p):
                    scene._held[id]=key
                    scene.press(key)
                    get_viewport().set_input_as_handled()
                    return
    func _notification(what):
        if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(scene):scene._held.clear()

static func decorate(game,ending:int):
    var at:Vector3=CAMP[ending]
    at.y=game._ground(at)
    Props.new(game.world).village(game,at,ending,true)
    game.region_world.features["Маяк на мысе" if ending==0 else "Ангары Зари"]=at

static func flat(p:Vector3)->Vector2:
    return Vector2(p.x,p.z)

func setup(game,chapter:int,first:int,data:Dictionary):
    g=game
    code=chapter
    prefs=data
    town=first
    name="ArcticService"
    _last_nav=g.nav.cursor
    g.nav.cursor=g.nav_points.size()
    _props=Props.new(self)
    var pad=InputPad.new()
    pad.scene=self
    g.hud.add_child(pad)
    var pos:Vector3
    match code:
        0:
            pos=Vector3(-4080,34.,2660.)
            _goal=Vector3(-4080,.12,1714.)
            _prompt="Посади самолёт на полосе 02 до темноты"
            _info="Полюс"
        1:
            pos=Vector3(-300,247.,-2600)
            for i in TRACES.size():_props.crack(TRACES[i],i)
            _goal=TRACES[0]
            _prompt="Сними три раскола • до 1,45 км"
        2:
            pos=Vector3(8220,108.,11570)
            _goal=Vector3(8220,.12,9890)
            _fire=_props.lights(_goal)
            _prompt="Найди костры и пройди над ними до 170 м"
            _info="Новая Земля"
        3:
            _village=CAMP[town]
            _village.y=g._ground(_village)
            _goal=_village+Vector3(36,8,15)
            _props.village(g,_village,town)
            pos=_goal+Vector3(0,239,2010)
            _drop=Markers.new()
            add_child(_drop)
            _drop.build(g,-1,false,false,true)
            _prompt="Доставь почту • «Груз» рядом с посёлком"
        4:
            _goal=g.region_world.features.get("Ледокол",Vector3(60,-12,-9800))+Vector3.UP*32.
            pos=Vector3(60,300,-5800)
            _prompt="Пройди вдоль пролива и сними ледокол"
        5:
            pos=Vector3(0,136,4460)
            var squad=Markers.new()
            add_child(squad)
            _flight=squad._airliner()
            _flight.position=Vector3(46,156,3690)
            _goal=_flight.position
            _prompt="Сблизься с научным бортом до 320 м"
        _:
            _goal=TARGET[code-6]
            _goal.y=g._ground(_goal)
            pos=_goal+Vector3(0,252,2680)
            _search_scene()
    var p=g.player
    p.air_start(2,pos,0.)
    p.stability_assist=g.assist
    p.engine=.61
    g.throttle=.61
    if code==0:
        p.speed=p.takeoff_speed*1.52
        p.velocity=Vector3(0,-p.speed*.035,-p.speed)
        p.engine=.23
        g.throttle=.23
        p.basis=Basis(Vector3.RIGHT,-.035)
    g.altitude=pos.y-g._ground(pos)
    g.gear_down=true
    g.phase="flight"
    g.last_air=true
    g.cam_frame=p.basis.get_rotation_quaternion()
    g._mechanisms(0.,Vector2.ZERO,0.)
    g._follow(1.)
    g._say(Journal.TITLES[chapter])
    if code>=6:_reflow()
    g.hud.resized.connect(_reflow)

func _reflow():
    if code<6:return
    var h=g.hud
    _map_window=h._instrument(Rect2(h._area.end.x-321.,h._area.position.y+144,128,128))

func mute():
    _active=false
    _held.clear()
    if is_instance_valid(g.hud) and g.hud.resized.is_connected(_reflow):g.hud.resized.disconnect(_reflow)
    if g.nav:g.nav.cursor=mini(_last_nav,g.nav_points.size())

func _search_scene():
    _chart=Registry.card(1)
    _center=flat(_goal)+Vector2(265,478)
    _focus=_center
    for v in [Vector3(-43,0,1570),Vector3(70,0,865),Vector3(-318,0,462)]:
        var p:Vector3=v+_goal
        p.y=g._ground(p)+.1
        if p.y<-9.:_props.launch_boat(p,true)
        _props.marker(p,_beacons.size()==2)
        _beacons.append(p)
    var origin:Vector3
    var end_point:=_goal
    if code==6:
        origin=_goal+Vector3(42,0,-439)
        end_point.x+=3.
        _vehicle=_props.truck(origin)
    elif code==7:
        # Stay inside the deep-water channel to avoid icebergs and shore.
        origin=Vector3(-166,-12,-6400)
        end_point.x+=5.
        _vehicle=_props.launch_boat(origin)
        _raft=_props.launch_boat(_goal,true)
    else:
        origin=Vector3(8100,142,8135)
        end_point+=Vector3(-1.6,36,0)
        _vehicle=_props.heli(origin)
        _vehicle.hide()
    _path=_props.track(g,origin,end_point,code-6)
    _vehicle.position=_path[0]
    _subject=_props.person(_goal+Vector3.UP*(.44 if code==7 else 0.))
    var kit:=Props.Kit.new()
    kit.ellipsoid(Vector3.ZERO,Vector3(1.25,1.25,1.25),Color("fff0b0"))
    _flash=_props.place(kit,_subject.position+Vector3(.54,1.9,0),"HandLamp",true)
    if code!=8:_flash.hide()
    _prompt="Ищи два флага на карте поиска"
    _info="Район поиска"

func _scanned()->Array:
    var flags:Array=[]
    for i in _clues:flags.append(flat(_beacons[i]))
    if _false_mark:flags.append(flat(_beacons[2]))
    return flags

func report(success:bool)->Dictionary:
    return {"id":code,"time":int(elapsed),"complete":success,"response":_boarding-_call if _boarding>0. else 0.,
        "target":flat(_goal),"current":flat(g.player.position),"heading":g.player.heading,"found":_confirmed,
        "center":_center,"visited":_observed.keys(),"radius":_radius,"focus":_focus,"flags":_scanned()}

func _survey():
    var p:=flat(g.player.position)
    if g.altitude<1240.:
        var cell:=Vector2i((((p-_center)/Journal.SIDE+Vector2.ONE*.5)*Journal.GRID).floor())
        if cell.x>=0 and cell.x<Journal.GRID and cell.y>=0 and cell.y<Journal.GRID:_observed[cell]=true
    if _clues<2 and p.distance_to(flat(_beacons[_clues]))<545. and g.altitude<780.:
        _clues+=1
        _radius=860. if _clues==1 else 305.
        _focus=flat(_goal)+Vector2(-123,178) if _clues==1 else flat(_goal)+Vector2(-52,61)
        _notice("След найден • район поиска сужен")
    if _call<0. and not _confirmed:
        if _clues<2:
            _prompt="Пройди над флагами • ниже 780 м"
            _pin=_beacons[_clues]
            _info="След %d / 2"%(_clues+1)
        else:
            _pin=Vector3(_focus.x,_goal.y,_focus.y)
            _prompt="Сними вспышку карманного фонаря" if code==8 else "Найди человека и нажми «Фото»"
            _info="Осмотр сектора"

func _los(pos:Vector3)->bool:
    var camera:Camera3D=g.camera
    if not camera.is_position_in_frustum(pos):return false
    var a:=camera.global_position
    var segments:=mini(90,maxi(3,ceili(a.distance_to(pos)/35.)))
    for i in range(1,segments):
        var point:=a.lerp(pos,float(i)/segments)
        if g._ground(point)>point.y-.3:return false
    # Exclude the last few metres of the icebreaker itself from occlusion.
    var cut:=pos.move_toward(a,104. if code==4 else 3.)
    if g.region_world.hit_structure(a,cut):return false
    return true

func _notice(s:String):
    _brief=s
    _until=elapsed+2.7
    g.sound.cue("click")

func _air_search(dt:float):
    if is_instance_valid(_raft):
        _raft.rotation.x=.021*sin(elapsed*1.7)
        _raft.position.y=_goal.y+.51+.09*sin(elapsed*2.7)
        if _boarding<0.:_subject.position=_raft.position+Vector3.UP*.14
    _flash.visible=code==8 and _call<0 and fposmod(elapsed+1.,6.5)<1.9
    if _flash.visible:
        _flash.scale=Vector3.ONE*(.098 if _capture else clampf(g.camera.position.distance_to(_flash.position)/370.,.06,5.1))
    if _call<0.:
        _last_scan-=dt
        if _last_scan<=0.:
            _last_scan=.18
            _survey()
        if _confirmed:
            _pin=_goal
            _prompt="Вызови помощь или продолжи осмотр"
            _info="Снимок готов"
        return
    var t:=elapsed-_call
    var travel:float=[21.,13.,16.][code-6]
    var u:=minf(t/travel,1.)
    if t>=travel and _boarding<0.:
        _boarding=elapsed
        _notice("Спасатели на месте")
    if _boarding>=0.:
        var load_time:=elapsed-_boarding
        if code==8:
            var cable:=_vehicle.get_node("Line")
            var height:=_vehicle.position.y-_goal.y
            var winch:=smoothstep(0.,2.8,load_time)
            var lift:=smoothstep(3.,7.8,load_time)
            cable.scale.y=maxf(.01,height*winch*(1.-lift))
            _subject.position.y=_goal.y+(height-.8)*lift
            _subject_on_board=load_time>=8.
        else:
            _subject.position=_subject.position.lerp(_vehicle.position,1.-exp(-dt*1.8))
            _subject_on_board=load_time>=2.6
        _subject.visible=not _subject_on_board
        if _subject_on_board:u=1.-clampf((load_time-(8. if code==8 else 2.6))/travel,0.,1.)
    var r:=u*(_path.size()-1)
    var i:=mini(_path.size()-2,floori(r))
    _vehicle.position=_path[i].lerp(_path[i+1],r-i)
    var dir:=_path[i+1]-_path[i]
    var yaw:=atan2(-dir.x,-dir.z)+(PI if _subject_on_board else 0.)
    _vehicle.rotation.y=lerp_angle(_vehicle.rotation.y,yaw,minf(1.,dt*5.))
    if code==8:
        _vehicle.get_node("Rotor").rotate_y(dt*21.)
        _vehicle.get_node("Tail").rotate_x(dt*36.)
        if _boarding<0.:_vehicle.get_node("Line").scale.y=.001
    if code==7:_vehicle.rotation.x=.043*sin(t*2.6)
    _pin=_vehicle.position
    if _subject_on_board:
        _prompt="Возвращение спасателей"
        _info="На борту"
        if u<=.0001:_complete("Спасательная операция завершена")
    elif _boarding>=0.:
        _prompt="Подъём человека на борт"
        _info="На месте"
    else:
        _prompt="Группа в пути • следи за полётом"
        _info="%d с до помощи"%ceili(travel-t)
    if g.distance_mode==2:_follow=false
    if _follow:
        var where:Vector3=_vehicle.position
        var offset:=Vector3(17,9,11)
        if code==8:offset=Vector3(44,13,35)
        g.camera.position=where+offset
        g.camera.position.y=maxf(g.camera.position.y,g._ground(g.camera.position)+3.)
        g.camera.look_at(where+Vector3.UP*(-10. if code==8 else 1.2))
        g.camera.fov=52.
        g.camera.reset_physics_interpolation()

func _complete(text:String,success:=true):
    if _finished:return
    _finished=true
    g._finish(text,success)

func tick(dt:float):
    if not _active or _finished or dt<=0 or g.paused:return
    elapsed+=dt
    var p=g.player
    _pin=_goal
    var gap:=flat(p.position).distance_to(flat(_goal))
    if code>=6:
        _air_search(dt)
    elif code==0:
        _info="Сумерки • %d с"%maxi(0,ceili(150.-elapsed))
        if elapsed>=150.:
            g.climate.select(3)
            _complete("Стемнело • попробуй ещё раз",false)
        elif not p.airborne and p.strip_index(p.position)==1:
            _prompt="Убери тягу и затормози"
            if p.speed<2.:_complete("Почта доставлена на Полюс")
    elif code==1:
        _info="Снимки • %d / 3"%_stage
        if _stage>=3 and not _capture:_complete("Три раскола отмечены")
    elif code==2:
        _fire.scale.y=1.+sin(elapsed*19.)*.14+sin(elapsed*11.)*.09
        _info="Высота %d м"%roundi(g.altitude)
        if gap<310. and g.altitude<=170. and p.airborne:_complete("Костры найдены")
    elif code==3:
        _info=["Мыс","Заря"][town]
        if _submitted:
            var fraction:=smoothstep(_last_goal,_last_goal+7.,elapsed)
            _drop.crate.position=_village.lerp(_goal,fraction)+Vector3.UP*12.*sin(fraction*PI)
            if fraction>=1.:_complete("Посылка прибыла • "+_info)
    elif code==4:
        _info="Поиск судна"
        if _stage>0 and not _capture:_complete("Ледокол найден")
    elif code==5:
        if _flight.position.z<1500.:
            _flight.position.x+=dt*31.
            _flight.position.y+=dt*13.
            _flight.rotation.y=lerp_angle(_flight.rotation.y,-.70,dt)
        _flight.position.z-=dt*48.
        if _stage==0:
            _pin=_flight.position
            _info="Научный рейс"
            if p.position.distance_to(_pin)<320.:
                _stage=1
                _notice("Контакт установлен • возвращайся")
            if _flight.position.z< -1000.:
                _flight.position=Vector3(46,156,3690)
                _flight.rotation=Vector3.ZERO
                _flight.reset_physics_interpolation()
        else:
            _pin=Vector3(0,.12,990)
            _prompt="Вернись на центральную полосу"
            _info="Домой • 01"
            if not p.airborne and p.strip_index(p.position)==0:
                _prompt="Затормози на полосе"
                if p.speed<2.:_complete("Финал • "+("Маяк на мысе" if prefs.get("first",0)==0 else "Ангары Зари"))
    if code>=6 and _call<0. and not _confirmed:
        _pin=_beacons[_clues] if _clues<2 else Vector3(_focus.x,_goal.y,_focus.y)
    _ray_counter-=dt
    if _ray_counter<=0.:
        _ray_counter=.10
        _visible=_los(_pin+Vector3.UP*.55) if _pin.distance_to(p.position)<2300. else false

func label(key:String)->String:
    if key=="tag":
        if code==3:return "" if _submitted else "ГРУЗ"
        if code>=6 and _call>=0.:return "ВЕРНУТЬ" if _follow else "СЛЕДИТЬ"
        if code>=6 and _confirmed:return "ВЫЗОВ"
        return "ФОТО"
    if key=="flare" and code>=6 and _call<0.:
        if _confirmed:return "ЕЩЁ ПОИСК"
        return "СХЕМА" if not _mini else "СКРЫТЬ"
    return ""

func press(key:String):
    if not _active or _finished or g.paused or label(key)=="":return
    if key=="flare":
        if _confirmed:
            _confirmed=false
            _notice("Продолжай поиск • фото сохранено")
        else:_mini=not _mini
        return
    if code==3:
        if g.player.position.distance_to(_goal)>485. or not g.player.airborne or g.altitude>320.:
            _notice("Ближе 485 м и ниже 320 м")
            return
        _submitted=true
        _last_goal=elapsed
        _village=g.player.position
        _drop.release(_village)
        _prompt="Парашют раскрылся"
        g.sound.cue("select")
        return
    if code>=6 and _call>=0.:
        if not _follow and g.distance_mode==2:
            _notice("Сначала выйди из кабины")
            return
        _follow=not _follow
        if _follow:_notice("Камера группы • полёт продолжается")
        else:
            g._follow(1.)
            g.camera.reset_physics_interpolation()
        return
    if code>=6 and _confirmed:
        _call=elapsed
        _vehicle.show()
        _notice("Координаты переданы")
        return
    if not _capture and elapsed-_last_photo>.45:_photo()

func _candidate()->int:
    # 0 = landscape, 1 = photo of the subject, 2 = unoccupied station.
    if code in [1,4]:
        if g.player.position.distance_to(_goal)<1450. and _los(_goal):return 1
        return 0
    if code<6:return 0
    var which:=0
    var min_dist:=INF
    for i in [1,2]:
        if i==2 and _false_mark:continue
        if i==1 and code==8 and not _flash.visible:continue
        var item:Vector3=_subject.position+Vector3.UP*1.6 if i==1 else _beacons[2]+Vector3.UP*10.
        if g.camera.position.distance_to(item)>1260. or not _los(item):continue
        var nearness:float=1.-(-g.camera.global_basis.z).dot(g.camera.global_position.direction_to(item))
        if nearness<min_dist:
            min_dist=nearness
            which=i
    return which

func _photo():
    var who:=_candidate()
    _last_photo=elapsed
    if code in [1,4] and who==0:
        _notice("Объект вне кадра или дальше 1,45 км")
        return
    if code>=6 and who==0:
        _notice("Нет сигнала в кадре" if code!=8 else "Дождись следующей вспышки")
        return
    _capture=true
    if is_instance_valid(_flash):
        _flash.scale=Vector3.ONE*.098
        _flash.reset_physics_interpolation()
    # Render one optical frame at a bounded size. The external chase camera
    # would put the biplane's wings directly across the photograph.
    var lens:SubViewport
    var texture:ViewportTexture
    if who>0:
        lens=SubViewport.new()
        lens.size=Vector2i(848,477)
        lens.world_3d=g.surface.world_3d
        lens.render_target_update_mode=SubViewport.UPDATE_ONCE
        lens.gui_disable_input=true
        add_child(lens)
        var eye:=Camera3D.new()
        lens.add_child(eye)
        var spot:=_goal
        if code>=6:spot=_beacons[2]+Vector3.UP*7. if who==2 else _subject.position+Vector3.UP
        var distance:float=g.camera.position.distance_to(spot)
        var span:=156. if code==1 else 198. if code==4 else 20. if who==2 else 9.0
        eye.near=maxf(.4,distance*.06)
        eye.far=g.camera.far
        eye.fov=clampf(rad_to_deg(2.*atan(span/maxf(1.,distance)*.5)),1.0,66.)
        var aim:Vector3=g.camera.position.direction_to(spot)
        eye.position=g.camera.position+aim*minf(72.,distance*.2)
        eye.look_at(spot,Vector3.UP if absf(aim.y)<.98 else Vector3.FORWARD)
        eye.reset_physics_interpolation()
        eye.make_current()
        texture=lens.get_texture()
    else:texture=g.surface.get_texture()
    await RenderingServer.frame_post_draw
    if lens:lens.queue_free()
    if not _active or not is_inside_tree() or g.phase=="end":
        _capture=false
        return
    var img:Image=texture.get_image() if texture else null
    if img and not img.is_empty():
        _archive(img)
    else:
        _capture=false
        _notice("Нет изображения. Повтори снимок")
        return
    _capture=false
    _inspected(who)

func _archive(img:Image):
    if img.get_width()>960:
        img.resize(960,maxi(1,roundi(960.*img.get_height()/img.get_width())),Image.INTERPOLATE_BILINEAR)
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://polar"))
    var name_tag:="user://polar/ice-%d-%d.jpg"%[int(Time.get_unix_time_from_system()),Time.get_ticks_msec()]
    if img.save_jpg(name_tag,.87)!=OK:
        _notice("Снимок распознан, в памяти мало места")
        return
    var album:Array=prefs.get("album",[]).duplicate()
    album.append([name_tag,code])
    if album.size()>30:
        var old:String=album.pop_front()[0]
        if old.get_base_dir()=="user://polar" and old.get_file().begins_with("ice-") and old.ends_with(".jpg") and FileAccess.file_exists(old):
            DirAccess.remove_absolute(ProjectSettings.globalize_path(old))
    prefs.album=album
    g._persist_in=.25

func _inspected(who:int):
    if who==2:
        _false_mark=true
        _notice("Старая метеостанция • исключена")
    elif code==1:
        _stage+=1
        if _stage<TRACES.size():_goal=TRACES[_stage]
        _notice("Снимок %d / 3 • раскол виден"%_stage)
    elif code==4:_stage=1
    elif code>=6:
        _confirmed=true
        _notice("Человек в кадре • вызови помощь")
    else:_notice("Снимок в дневнике")

func _tap(h,key:String):
    var text:=label(key)
    if text=="":return
    var rect:Rect2=h._buttons[key]
    var center:=rect.get_center()
    var tone:=ORANGE if text in ["ВЫЗОВ","ГРУЗ"] else SKY
    h._plate(rect,tone,true)
    var sz:=17
    while sz>10 and h._width(text,sz)>rect.size.x-12:sz-=1
    if key=="tag":
        h._icon("camera" if text=="ФОТО" else "chart",center-Vector2(0,12),28,tone)
        center.y+=15
    h._text(text,center,sz,tone)

func paint(h):
    if not _active or _finished or g.paused or g.hidden_ui:return
    var area:Rect2=h._area
    var tag:=Rect2(area.end.x-344.,area.position.y,192,58)
    var mid:=tag.get_center()
    h._plate(tag)
    var course:=flat(_pin)-flat(g.player.position)
    var angle:=atan2(course.x,-course.y)-float(g.player.heading)
    var tip:=Vector2.UP.rotated(angle)*15.
    var sideways:=tip.orthogonal()*.58
    var hub:=mid-Vector2(70,0)
    h.draw_circle(hub,19,h.EDGE,false,1.,true)
    h.draw_colored_polygon(PackedVector2Array([hub+tip,hub-tip*.69+sideways,hub-tip*.35,hub-tip*.69-sideways]),ORANGE)
    var sz:=16
    while sz>11 and h._width(_info,sz)>132:sz-=1
    h._text(_info,mid+Vector2(20,-12),sz,SKY)
    h._text("%d м"%roundi(course.length()),mid+Vector2(20,10),17,ORANGE)
    if code>=6 and _mini and _map_window.has_area() and not _follow:
        Journal.grid(h,_map_window,report(false),_chart)
    _tap(h,"tag")
    _tap(h,"flare")
    if not _follow and _visible and not (code==8 and not _flash.visible and _clues>=2 and not _confirmed):
        var point:Vector2=g.camera.unproject_position(_pin)*h.size/Vector2(g.surface.size)
        if area.grow(-32.).has_point(point):
            for x in [-1,1]:
                for y in [-1,1]:
                    var corner:=point+Vector2(17*x,17*y)
                    h.draw_line(corner,corner-Vector2(7*x,0),SKY,1.8,true)
                    h.draw_line(corner,corner-Vector2(0,7*y),SKY,1.8,true)
    if g.toast_left>0. or h.looking:return
    var prompt:=_brief if _until>elapsed else "Камера группы • полёт продолжается" if _follow else _prompt
    sz=18
    while sz>12 and h._width(prompt,sz)>379.:sz-=1
    var half:=Vector2(h._width(prompt,sz)*.5+14.,21)
    var where:=Vector2(area.get_center().x,area.end.y-110)
    h._plate(Rect2(where-half,half*2),SKY)
    h._text(prompt,where,sz,ORANGE if _until>elapsed else h.WHITE)

# Only serialize game data. Rescue trucks and the local chart are rebuilt
# on launch before their position and search stage are restored.
const FLAGS=["_clues","_false_mark","_observed","_stage","_confirmed","_radius","_focus","_goal","_call","_boarding","_submitted","_village","_last_goal","elapsed"]
func snapshot()->Dictionary:
    var s:Dictionary={}
    for k in FLAGS:s[k]=get(k)
    for k in ["transform","velocity","airborne","speed","roll","pitch","heading","engine","_path"]:s[k]=g.player.get(k)
    s.fuel=g.dynamics.fuel
    s.throttle=g.throttle
    s.integrity=g.condition.integrity.duplicate()
    if _flight:s.plane=_flight.transform
    return s.duplicate(true)

func restore(s:Dictionary):
    for k in FLAGS:
        if not s.has(k):return
    for k in FLAGS:set(k,s[k])
    for k in ["transform","velocity","airborne","speed","roll","pitch","heading","engine","_path"]:g.player.set(k,s[k])
    g.dynamics.fuel=s.fuel
    g.throttle=s.throttle
    g.condition.integrity.assign(s.integrity)
    g.last_air=s.airborne
    g.phase="flight" if s.airborne else "runway"
    g.altitude=s.transform.origin.y-g._ground(s.transform.origin)
    g.cam_frame=s.transform.basis.get_rotation_quaternion().normalized()
    g._follow(1.)
    if _flight:_flight.transform=s.plane
    if _submitted:_drop.release(_village)
    if _call>=0.:_vehicle.show()
    g.world.reset_physics_interpolation()
