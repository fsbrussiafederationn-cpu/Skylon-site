extends Control
## Painted in logical landscape coordinates, with full-bleed scenery on wide screens.
const Deck=preload("res://lobby/deck.gd")
var deck:=Deck.new()
var handbook=preload("res://lobby/handbook.gd").new()
var history=preload("res://lobby/history.gd").new()
var board16=preload("res://sortie/board.gd").new()
const Fleet=preload("res://fleet/catalog.gd")
var shop=preload("res://fleet/shop.gd").new()
const Metal=preload("res://lobby/metal.gd")
const TYPES:=["Тяжёлый истребитель","Манёвренный истребитель","Винтовой биплан"]
var _from_hangar:=false
var _show_tip:=0.
const FONT = preload("res://fonts/Onest.ttf")
const DISPLAY = preload("res://fonts/NotoSansDisplay-Italic.ttf")
const PLATE = preload("res://lobby/plate.png")
const PILOT = preload("res://lobby/pilot.png")
const AIRCRAFT = preload("res://planes/aircraft.gd")
const GOLD := Color("ffd093")
const WHITE := Color("f1f3f6")
const SILVER := Color("b1bfd0")
const INK := Color("0b111c")
const ALIGN := HORIZONTAL_ALIGNMENT_CENTER
const Graphics=preload("res://flight/graphics.gd")
const REG=preload("res://maps/registry.gd")
const CATALOG=preload("res://missions/catalog.gd")
var cards:Array=[]
var advanced
var _refresh:=0.
var _old_panel:="."
var _old_hover:="."
var _paint_requested:=true
const TABS:=["ДОСЬЕ","ЖУРНАЛ","НАГРАДЫ","ЭМБЛЕМЫ"]
const COLORS:=[Color("ffd093"),Color("94d9ff"),Color("77dfbb"),Color("ff946f"),Color("c4b8ff"),Color("ffe07b")]
const PRICES:=[0,0,0,150,300,500]
const SIGNS:=["Сокол","Север","Вершина","Факел","Орбита","Ас"]
var game
const EXTRA:=["tune","mix","instruments","weather","contracts","courses"]
const TITLES:=["НАСТРОЙКА САМОЛЁТА","ЗВУК","ПРИБОРЫ","ПОГОДА И ВРЕМЯ","ЗАДАНИЯ","ВЫБОР ТРАССЫ"]
var tab:=0
var editor
var name_field:LineEdit
var _promo_from:=""
var _promo_done:=false
var edit_badge:=0
var edit_error:=""
var offer:=-1
var panel := ""
var stage: SubViewport
var orbit: Camera3D
var display_plane
var icons := {}
var fonts := {}
var buttons := {}
var hover := ""
var _next_pose:=0.
var t := 0.
var drag := -10
var down := ""
var start := Vector2.ZERO
var yaw := 0.
var _angle_y:=.205
var _turn_start:=0.
var _turn_manual:=false
var _turn_offset:=0.
var _rim:DirectionalLight3D
var _key_light:DirectionalLight3D
func reset_view():
    _angle_y=.205
    _turn_start=t
    _turn_manual=false
    _turn_offset=0.
    yaw=0.
var offset := Vector2.ZERO
var w := 1280.
var h := 720.
var left := 0.
var right := 1280.
var cx := 640.
var cy := 360.
var lesson := 0
var academy=preload("res://physics/academy.gd").new()
const ROTOR_LESSONS := [
    ["Общий шаг","Сдвинь рычаг «Шаг» вверх для набора высоты.","В режиме стабилизации середина удерживает высоту.","Педали под ручкой поворачивают корпус.","Кнопка «Висение» выравнивает и замедляет машину."],
    ["Управление наклоном","В стабилизации наклон следует за ручкой.","Отклони ручку вперёд для разгона, назад для","торможения. Небольшой крен задаёт поворот.","У края хода ручки возможен полный оборот."],
    ["Ручной режим","Нажми «Стабилизация» для перехода в ручной режим.","Стик меняет скорость вращения. В центре ручки","вертолёт сохраняет наклон. В перевёрнутом полёте","теряется высота. Для возврата нажми «Висение»."]
]
var _curriculum:Array=[]
var _lesson_id:=-1
func _lessons()->Array:
    var id:int=game.vehicle_id()
    if id!=_lesson_id:
        _lesson_id=id
        _curriculum=preload("res://physics/syllabus.gd").help(id)
        if Fleet.rotor(id):_curriculum=ROTOR_LESSONS+_curriculum
        lesson=posmod(lesson,_curriculum.size())
    return _curriculum

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    for key in ["warehouse","settings","calendar-days","coins","trophy","users-round","chart-no-axes-column-increasing","medal","mail","bell","plane","chevrons-right","chevron-left","chevron-right","play","camera","check","circle-help","badge-check","x","radio","compass","orbit","eraser","mountain-snow","waves","trees","building-2","brick-wall"]:
        icons[key] = load("res://lobby/icons/"+key+".svg")
    if game.phase == "menu":
        _stage()

func _stage():
    stage = SubViewport.new()
    stage.world_3d = World3D.new()
    stage.transparent_bg = true
    stage.size = Vector2i(1080,460)
    stage.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    stage.msaa_3d = Viewport.MSAA_2X
    stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    add_child(stage)
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color(0,0,0,0)
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("a6b2d8")
    env.ambient_light_energy = .62
    stage.world_3d.environment = env
    for params in [[Vector3(-37,68,0),Color("c4d6ff"),1.23],[Vector3(-9,-153,0),Color("ffae6e"),3.2]]:
        var sun := DirectionalLight3D.new()
        stage.add_child(sun)
        sun.rotation_degrees = params[0]
        sun.light_color = params[1]
        sun.light_energy = params[2]
        if not _key_light:_key_light=sun
    _rim=DirectionalLight3D.new()
    stage.add_child(_rim)
    _rim.light_color=Color("f6ce9c")
    _rim.light_energy=1.6
    _rim.rotation_degrees=Vector3(-19,-56,0)
    _rim.visible=false
    orbit = Camera3D.new()
    orbit.fov = 20
    stage.add_child(orbit)
    display_plane = AIRCRAFT.new()
    stage.add_child(display_plane)
    _select(game.vehicle_id())

func open_shop(id:=3):
    shop.from_hangar=panel=="hangar"
    panel="shop"
    shop.inspect(self,id)
    hover=""

func _owned()->Array:
    var items:=[0,1,2]
    items.append_array(game.purchases)
    return items

func _rotate_choice(dir:int):
    var ids:=_owned()
    var i:=posmod(ids.find(game.vehicle_id())+dir,ids.size())
    _click("plane"+str(ids[i]))

func _select(k:int):
    if not game.select_vehicle(k):return
    shop.page=int(_owned().find(k)/3)
    reset_view()
    display_plane.setup(k)
    display_plane.show_slots()
    if display_plane.wing and game.get("sortie"):
        var rack:Dictionary=game.sortie.preset(k)
        display_plane.wing.configure(rack.hardpoints,game.sortie.Stores.resolve(k,rack))
    if (k<3 or Fleet.flanker(k)) and game.get("career"):game.career.decorate(game,display_plane)
    update_quality()
    if game.get("sortie"):
        preload("res://sortie/finish.gd").paint(game,display_plane)
        history.decal.update(game,display_plane)
    _pose()

func update_quality():
    if not is_instance_valid(stage):return
    var grade:=mini(2,game.effective_quality)
    stage.size=[Vector2i(864,368),Vector2i(1296,552),Vector2i(1728,736)][grade]
    stage.msaa_3d=Viewport.MSAA_DISABLED if grade==0 else Viewport.MSAA_2X
    stage.render_target_update_mode=SubViewport.UPDATE_ONCE
    display_plane.set_quality(grade)
    var rotor:=Fleet.rotor(display_plane.model_id)
    _rim.visible=rotor
    stage.get_child(1).light_energy=1.46 if rotor else 3.2
    _key_light.rotation_degrees=Vector3(-54,24,0) if rotor else Vector3(-37,68,0)
    _key_light.light_energy=1.94 if rotor else 1.23
    _key_light.directional_shadow_max_distance=60.
    _key_light.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
    _key_light.shadow_enabled=rotor and grade>0
    stage.world_3d.environment.ambient_light_energy=.39 if rotor else .62

func _pose():
    if panel=="maintenance":
        history.pose(self)
        return
    var id:int=display_plane.model_id
    if panel=="ops" and board16.tab==4 and board16.finish.focuses:
        var a:float=-.42+yaw
        var elevation:float=board16.finish.elevation
        var axis:=Vector3(cos(a),elevation,sin(a))
        var focus:=Vector3.UP*float(Fleet.HEIGHT[id])*.475
        var span:=maxf(Fleet.SPAN[id],Fleet.LENGTH[id])
        var distance:=maxf(span*1.55,span*(.765+elevation*2.22)+Fleet.HEIGHT[id]*.67)
        orbit.position=focus+axis*distance
        orbit.look_at(focus)
        return
    if id>=3:
        var rotor:=Fleet.rotor(id)
        var a:float=-.89+yaw+sin(t*.19)*.028
        var distance:float=[26.2,29.,25.,19.5,15.,18.5,17.,23.,33.,32.,32.,25.,48.,48.][id-3]
        var focus:=Vector3(0.,float(Fleet.HEIGHT[id])*.51,0.)
        if Fleet.flanker(id):
            a=-.59+yaw+sin(t*.19)*.028
            focus.y=2.7
        if rotor:
            if not _turn_manual:
                var reduce:bool=game.get("up")!=null and game.up.has("mobile") and game.up.mobile.prefs.get("reduced",false)
                _turn_offset=.28*sin((t-_turn_start)*.52) if not reduce and panel in ["shop","hangar"] else 0.
            a=-.98+yaw+_turn_offset
            distance+=maxf(0.,_angle_y-.2)*24.+maxf(sin(a),0.)*(5.6+_angle_y*15.)
            focus.y-=.24
            focus.z=-1.24
        orbit.position=focus+Vector3(cos(a),_angle_y if rotor else .108,sin(a))*distance
        orbit.look_at(focus)
        return
    var a := (-.545 if panel=="hangar" else -.73)+yaw+sin(t*.19)*.028
    var d := 31. if game.kind!=2 else 20.
    var target := Vector3(0,[2.45,2.1,1.8][game.kind],0)
    orbit.position = target+Vector3(cos(a),.088 if panel=="hangar" else .038,sin(a))*d
    orbit.look_at(target)

func _process(dt):
    t += dt
    if panel=="academy" and academy.example.active:
        academy.example.tick(self,dt)
    if _show_tip>0.:
        _show_tip=maxf(0.,_show_tip-dt)
        if _show_tip==0.:_paint_requested=true
    if stage and panel in ["","hangar","shop","ops","maintenance"] and not is_instance_valid(editor):
        # The idle orbit is very slow. Use the full display rate only on drag.
        if drag!=-10 or _old_panel!=panel or _paint_requested or t>=_next_pose:
            _pose()
            stage.render_target_update_mode=SubViewport.UPDATE_ONCE
            _next_pose=t+.05
    if is_instance_valid(name_field):
        _field_rect()

    _refresh+=dt
    var ray_view:bool=(panel=="ops" and board16.tab==4 and not board16.airborne) or panel=="academy"
    if _old_panel!=panel or _old_hover!=hover or _paint_requested or _refresh>(.05 if ray_view else .5) or (ray_view and drag!=-10):
        _paint_requested=false
        _refresh=0.
        _old_panel=panel
        _old_hover=hover
        queue_redraw()

func _font(weight:int,display:bool=false) -> Font:
    # Separate typographic roles: Cyrillic text, native italic aircraft lettering.
    var stroke:=clampi(weight-10 if display else weight-85,420,870)
    var key:=stroke*2+int(display)
    if not fonts.has(key):
        var f:=FontVariation.new()
        f.base_font=DISPLAY if display else FONT
        f.variation_opentype={0x77676874:float(stroke),0x77647468:93.} if display else {0x77676874:float(stroke)}
        fonts[key]=f
    return fonts[key]

func wordmark()->Font:
    if not fonts.has(-1):
        var f:=FontVariation.new()
        f.base_font=DISPLAY
        f.variation_opentype={0x77676874:900.,0x77647468:99.}
        f.variation_transform=Transform2D(Vector2.RIGHT,Vector2(-.105,1.),Vector2.ZERO)
        fonts[-1]=f
    return fonts[-1]

func txt(x:float,y:float,s:String,pt:=20,c:=WHITE,bold:=600,sloped:=false,width:float=-1,aligned:=HORIZONTAL_ALIGNMENT_LEFT):
    var font:=_font(bold,sloped)
    var at:=Vector2(roundf(x),roundf(y))
    if panel in ["","hangar","shop","pause"]:
        draw_string(font,at+Vector2.DOWN,s,aligned,width,pt,Color(0,0,0,.52*c.a))
    draw_string(font,at,s,aligned,width,pt,c)

func ico(key:String,x:float,y:float,d:float,c:=WHITE):
    draw_texture_rect(icons[key],Rect2(x-d*.5,y-d*.5,d,d),false,c)

func zone(key:String,r:Rect2):
    buttons[key] = r

func shape(r:Rect2) -> PackedVector2Array:
    var p := r.position
    var e := r.end
    var k := minf(16,r.size.y*.24)
    return PackedVector2Array([p+Vector2(k,0),Vector2(e.x-4,p.y),Vector2(e.x,p.y+5),e-Vector2(0,k),e-Vector2(k,0),Vector2(p.x+4,e.y),Vector2(p.x,e.y-5),p+Vector2(0,k)])

func plate(r:Rect2,key:String="",lit:=false,solid:=false):
    if key!="":zone(key,r)
    var focus:=key!="" and (hover==key or down==key)
    var tint:=Color("151e27f8") if solid else Color("101821de")
    if lit:tint=Color("202e3af5")
    if focus:tint=tint.lightened(.052)
    draw_rect(r,tint)
    draw_rect(r,Color("d8e6f329"),false,1.)
    if lit:draw_rect(Rect2(r.position,Vector2(3.,r.size.y)),GOLD)

func fade(r:Rect2,col1:Color,col2:Color,vert:=true):
    var a := r.position
    var b := r.end
    draw_polygon(PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)]),PackedColorArray([col1,col1 if vert else col2,col2,col2 if vert else col1]))

func _shadow(x:float,y:float,rx:float,ry:float):
    draw_set_transform(Vector2(x,y),0,Vector2(1,ry/rx))
    for j in 15:
        draw_circle(Vector2.ZERO,rx*(1.-j*.049),Color(.01,.015,.023,.115))
    draw_set_transform(Vector2.ZERO)

func _draw():
    buttons.clear()
    if is_instance_valid(editor):return
    w = size.x
    h = size.y
    left = 0
    right = w
    if OS.has_feature("mobile"):
        var safe := DisplayServer.get_display_safe_area()
        var sz := DisplayServer.screen_get_size()
        left = maxf(0.,w*safe.position.x/maxf(1,sz.x)-12)
        right -= maxf(0.,w*(sz.x-safe.end.x)/maxf(1,sz.x)-12) if safe.has_area() else 0.
    cx = w*.5
    cy = h*.5
    if panel=="handbook":
        handbook.paint(self)
        return
    if panel=="maintenance":
        history.draw(self)
        return
    if panel=="academy":
        academy.draw(self)
        return
    if panel=="ops":
        board16.paint()
        return
    if panel=="plan":
        deck.plan(self)
        return
    if stage and panel=="promo":
        if _promo_from=="shop":shop.draw(self)
        else:_main()
        _draw_promo()
        return
    if stage and panel=="shop":
        shop.draw(self)
        return
    if stage:
        _main()
    if panel!="" and panel!="hangar":
        _popup()

func _main():
    var showroom:=panel in ["hangar","aircraft_info"]
    var scale_bg := maxf(h/720.,w/1280.)
    var dims := Vector2(1280,720)*scale_bg
    var plate_pos:=(size-dims)*.5
    # Keep the runway in perspective under the tyres even at extra-wide ratios.
    if showroom:
        dims.y=maxf(h*1.1,dims.y)
        plate_pos.y=h*.445-dims.y*.612
    draw_texture_rect(PLATE,Rect2(plate_pos,dims),false)
    fade(Rect2(0,0,w,245),Color(.018,.031,.065,.84),Color(0,0,0,0))
    fade(Rect2(0,h-160,w,160),Color(0,0,0,0),Color(.008,.015,.028,.75))
    fade(Rect2(0,0,420,h),Color(.015,.028,.055,.65),Color(0,0,0,0),false)
    if not showroom:Deck.hangar_wall(self)
    var mid := (left+right)*.5+32. if showroom else cx+114.
    var z := minf(1.24,(right-left)/1190.) if showroom else (minf(1.33,(right-left)/1176.) if game.vehicle_id()<2 else 1.08)
    var centre_y:=h*.392 if showroom else cy+14.
    if showroom and game.kind==2 and game.vehicle_id()==2:centre_y-=24.
    var dest := Rect2(mid-540*z,centre_y-230*z,1080*z,460*z)
    var ground:float = centre_y+[104.,94.,116.][game.kind]*float(z)
    if showroom or game.vehicle_id()>=3:
        ground=dest.position.y+dest.size.y*orbit.unproject_position(Vector3.ZERO).y/stage.size.y
    var tex := stage.get_texture()
    draw_set_transform(Vector2(0,2.*ground),0,Vector2(1,-1))
    draw_texture_rect(tex,dest,false,Color(.74,.73,.85,.25))
    draw_set_transform(Vector2.ZERO)
    _shadow(mid-30,ground+3,433*z,39*z)
    draw_texture_rect(tex,dest,false)
    if not showroom:
        var px := cx-91.
        _shadow(px-32,cy+315,143,18)
        draw_texture_rect(PILOT,Rect2(px-147,cy-265,294,588),false,Color(1.19,1.14,1.14))
    if showroom:
        _header()
        _selector()
    else:Deck.home(self)

func _header():
    var cockpit:=panel in ["hangar","aircraft_info"]
    var x := left
    if cockpit:
        draw_rect(Rect2(0,0,w,78),Color("080c14e0"))
        draw_line(Vector2(0,78),Vector2(w,78),Color("8b96a58a"))
        _keycap(Rect2(x+14,11,78,54),"back","")
        ico("chevron-left",x+53,38,33)
        x+=91.
    var logo_left:=x+10. if cockpit else 0.
    var logo := PackedVector2Array([Vector2(logo_left,0),Vector2(x+409,0),Vector2(x+363,66),Vector2(x+309,87),Vector2(logo_left,87)])
    draw_colored_polygon(logo,Color(.017,.027,.049,.65))
    draw_polyline(logo,Color(.77,.85,1,.38),1,true)
    draw_colored_polygon(PackedVector2Array([Vector2(x+30,68),Vector2(x+320,65),Vector2(x+381,22),Vector2(x+322,70),Vector2(x+188,70),Vector2(x+175,76),Vector2(x+166,71)]),Color("c6372e"))
    var title := wordmark()
    var measure := title.get_string_size("ПОЗЫВНОЙ",HORIZONTAL_ALIGNMENT_LEFT,-1,42).x
    draw_set_transform(Vector2(x+34,60),0,Vector2(286./measure,1))
    draw_string(title,Vector2(1,3),"ПОЗЫВНОЙ",HORIZONTAL_ALIGNMENT_LEFT,-1,42,Color.BLACK)
    draw_string(title,Vector2.ZERO,"ПОЗЫВНОЙ",HORIZONTAL_ALIGNMENT_LEFT,-1,42,Color("e4e6eb"))
    draw_set_transform(Vector2.ZERO)
    x += 410.
    var available:=minf(295.,right-448.-x)
    zone("profile_top",Rect2(x-8,8,available+8.,62))
    _crest(Vector2(x+24,36),game.badge,51)
    var fs:=20
    while fs>14 and _font(650).get_string_size(game.callsign,ALIGN,-1,fs).x>available-65.:fs-=1
    txt(x+63,33,game.callsign,fs,WHITE,650,false,available-65.)
    txt(x+63,57,"Ур. %d"%(1+int(game.xp/100.)),15)
    var meter:=maxf(0.,available-134.)
    draw_rect(Rect2(x+128,48,meter,6),Color(1,1,1,.19))
    draw_rect(Rect2(x+128,48,meter*(game.xp%100)/100.,6),WHITE)
    x = right-440.
    _keycap(Rect2(x,11,206,51),"money_top","")
    txt(x+20,46,"G",29,GOLD,850)
    txt(x+54,44,str(game.gold),23,WHITE,650,false,100,ALIGN)
    ico("chevron-right",x+184,36,23,SILVER)
    for j in 3:
        var xx := right-201+76*j
        zone(["notice","mail","settings_top"][j],Rect2(xx-32,4,64,62))
        ico(["bell","mail","settings"][j],xx,35,29,Color("d7dce5"))
        if j==0 and not game.read_notice: draw_circle(Vector2(xx+13,22),5,Color("ef3740"))

func _keycap(r:Rect2,key:String,label:String,gold:=false,pt:=20,icon:=""):
    zone(key,r)
    var pressed:=down==key
    Metal.draw(self,r,gold,pressed)
    var ink:=Color("171005") if gold else WHITE
    if label.is_empty():return
    var c:=r.get_center()+Vector2(0,1. if pressed else 0.)
    var ps:=pt
    var reserved:=r.size.y*.82 if icon!="" else 0.
    var tw:=r.size.x-reserved-14.
    var face:=_font(810,true)
    while ps>13 and face.get_string_size(label,ALIGN,-1,ps).x>tw:ps-=1
    if icon!="":_relief(icon,r.position.x+reserved*.66,c.y,r.size.y*.54,gold)
    var base:=Vector2(r.position.x+reserved+7,c.y+ps*.345)
    draw_string(face,base+Vector2(0,2),label,ALIGN,tw,ps,Color(1,.82,.49,.5) if gold else Color(0,0,0,.92))
    draw_string(face,base,label,ALIGN,tw,ps,ink)

func _relief(key:String,x:float,y:float,d:float,gold:=false):
    if key=="tools":
        var at:=Vector2(x,y)
        var v:=Vector2(.31,-.31)*d
        for offset in [2.,0.]:
            var color:=Color("050910") if offset>0 else WHITE
            var p:=at+Vector2(0,offset)
            draw_line(p-v,p+v,color,d*.126,true)
            draw_arc(p-v,d*.102,0,TAU,20,color,d*.072,true)
            draw_arc(p+v*.93,d*.15,-.14,PI*1.54,22,color,d*.11,true)
            var w:=Vector2(v.x,-v.y)
            draw_line(p-w*1.22,p+w*1.08,color,d*.086,true)
            draw_line(p+w*.44,p+w*1.15,color,d*.207,true)
            draw_line(p-w*.94,p-w*1.22,color,d*.153,true)
        return
    ico(key,x,y,d*.86,Color("1c160b") if gold else Color("e4e6ed"))

func _depart(r:Rect2):
    Deck.depart(self,r)

func _selector():
    if game.get("up") and game.up.has("races") and game.up.races.has_method("draw_cup"):game.up.races.draw_cup()
    var start_x:=left+22.
    var span:=right-left-44.
    var gap:=12.
    var action_w:=clampf(span*.212,235.,380.)
    var tile_w:=(span-action_w-gap)/3.
    var tile_h:=clampf(tile_w*.53,168.,h*.285)
    var top:=h-21.-tile_h
    fade(Rect2(0,top-97,w,h-top+97),Color(INK,0.),Color("040608f9"))
    var id:int=game.vehicle_id()
    var owned:=_owned()
    var first:int=shop.page*3
    var count:=ceili(owned.size()/3.)
    txt(start_x+10,118,"АНГАР    /    %02d"%owned.size(),20,GOLD,750,true)
    _keycap(Rect2(right-228,100,206,56),"shop","МАГАЗИН",false,20,"coins")
    _keycap(Rect2(right-228,166,206,56),"ops","ОСНАЩЕНИЕ",false,18,"settings")
    _keycap(Rect2(right-228,232,206,56),"history","ЖУРНАЛ БОРТА",false,18)
    if count>1:
        _keycap(Rect2(start_x,top-76.,65.,55.),"shelf_left","")
        ico("chevron-left",start_x+32,top-49.,26)
        txt(start_x+69,top-41.,"%d / %d"%[shop.page+1,count],20,GOLD,700,false,73,ALIGN)
        _keycap(Rect2(start_x+148,top-76.,65.,55.),"shelf_right","")
        ico("chevron-right",start_x+181,top-49.,26)
    txt(start_x+8,177,game.vehicle_name(),(40 if game.kind==2 else 52),WHITE,850,true)
    txt(start_x+10,205,TYPES[id] if id<3 else Fleet.CLASSES[id],20,WHITE,600,true)
    if Fleet.flanker(id):
        var style:int=game.service.airframes[id].skin
        _keycap(Rect2(start_x,224,255,50),"jet_paint","ОКРАСКА · "+game.career.PAINT[style][0],false,17)
    var hint:="Проведите для осмотра"
    if _show_tip>0.:hint="Ещё раз по карточке — характеристики"
    var len_hint:=_font(570).get_string_size(hint,ALIGN,-1,18).x
    ico("orbit",cx-len_hint*.5-15.,top-40.,25,SILVER)
    txt(cx-len_hint*.5+9.,top-34.,hint,18,WHITE,570)
    var shown:=mini(3,owned.size()-first)
    shop.apron(self,Rect2(start_x,top,3.*tile_w,tile_h))
    for index in shown:
        var i:int=owned[first+index]
        var r:=Rect2(start_x+tile_w*index,top,tile_w,tile_h)
        var k:="plane"+str(i)
        var selected:bool=id==i
        zone(k,r)
        shop.tile(self,r,i,selected,down==k)
    var x:=right-22.-action_w
    var tool_h:=floorf(tile_h*.38)
    if id>=3:_keycap(Rect2(x,top,action_w,tool_h),"info","ХАРАКТЕРИСТИКИ",false,roundi(tool_h*.33),"plane")
    else:_keycap(Rect2(x,top,action_w,tool_h),"workshop","МАСТЕРСКАЯ",false,roundi(tool_h*.34),"tools")
    _depart(Rect2(x,top+tool_h+gap,action_w,tile_h-tool_h-gap))

func _aircraft_info():
    var k:int=game.vehicle_id()
    var profile:Dictionary=game.Pilot.PROFILES[game.kind]
    var box:=Rect2(cx-384,cy-235,768,470)
    var x:=box.position.x
    var y:=box.position.y
    plate(box,"",false,true)
    shop.picture(self,Rect2(x+22,y+22,322,158),k)
    txt(x+375,y+86,Fleet.NAMES[k],35,GOLD,820,true)
    txt(x+375,y+126,TYPES[k] if k<3 else Fleet.CLASSES[k],20,WHITE,630)
    _keycap(Rect2(box.end.x-76,y+13,60,48),"back","×",false,26)
    var labels:=["Крейсерская скорость","Максимум на высоте" if k!=2 else "Максимальная скорость","Шасси"]
    var values:=["%d км/ч"%profile.cruise_kmh,"%d км/ч"%profile.top_kmh,"Фиксированные" if k==2 else "Убираемые"]
    if k>=3:
        labels=["Крейсерская скорость","Максимальная скорость","Управление" if Fleet.rotor(k) else "Размах крыла"]
        values=["%d км/ч"%Fleet.CRUISE_KMH[k],"%d км/ч"%Fleet.TOP_KMH[k],"Шаг и зависание" if Fleet.rotor(k) else "%.1f м"%Fleet.SPAN[k]]
    for row in 3:
        var yy:=y+196.+row*57.
        draw_line(Vector2(x+28,yy),Vector2(box.end.x-28,yy),Color("51607199"))
        txt(x+34,yy+37.,labels[row],22,SILVER,560)
        txt(x+391,yy+37.,values[row],22,WHITE,700,false,340,HORIZONTAL_ALIGNMENT_RIGHT)
    _keycap(Rect2(x+178,y+384,412,60),"done","ВЕРНУТЬСЯ В АНГАР",true,22)

func _btn(x:float,y:float,length:float,key:String,label:String,on:=false):
    _keycap(Rect2(x,y,length,54),key,label,on)

func _popup():
    buttons.clear()
    draw_rect(Rect2(Vector2.ZERO,size),Color(.01,.02,.04,.68))
    if panel=="operations":
        Deck.operations(self)
        return
    if panel=="aircraft_info":
        _aircraft_info()
        return
    if panel=="plus":
        game.plus.draw(self)
        return
    if panel in EXTRA or panel in ["settings","dossier","edit","events","maps","advanced"]:
        _wide()
        return
    var x := cx-352
    var y := cy-240
    plate(Rect2(x,y,704,480),"",false,true)
    var titles := {"settings":"НАСТРОЙКИ","events":"РЕЖИМ ПОЛЁТА","credits":"КОМАНДА И МОДЕЛИ","pilots":"АВИАГРУППА","money":"ВАЛЮТА   /   G","mail":"ПАМЯТКА ПИЛОТА","notice":"ПОЛЁТНОЕ ЗАДАНИЕ","pause":"ПАУЗА","guide":"ШКОЛА ПИЛОТАЖА","end":"ИТОГИ ВЫЛЕТА","loading":"ПОДГОТОВКА К ВЫЛЕТУ"}
    txt(x+34,y+53,titles.get(panel,""),27,GOLD,750,true)
    if panel=="pause":_keycap(Rect2(x+387.,y+17.,218.,46.),"handbook","ПАМЯТКА ПИЛОТА",false,17)
    if panel!="end" and panel!="loading":
        zone("back",Rect2(x+618,y+6,76,76))
        ico("x",x+655,y+43,29)
    draw_line(Vector2(x+34,y+77),Vector2(x+662,y+77),Color(.58,.68,.8,.29))
    var lines := []
    match panel:
        "loading": lines=[game.vehicle_name(),REG.NAMES[game.region]+("   /   Boeing    500 км" if game.get("loading_escort") else "   /   60 × 60 км")]
        "pause":
            _btn(x+100,y+102,242,"done","ПРОДОЛЖИТЬ",true)
            _btn(x+362,y+102,242,"ops","БОРТ")
            _btn(x+100,y+177,242,"guide","ШКОЛА ПИЛОТАЖА")
            _btn(x+362,y+177,242,"photo","ФОТОРЕЖИМ")
            _btn(x+100,y+252,242,"layout","КНОПКИ HUD")
            _btn(x+362,y+252,242,"plus","ЕЩЁ   +")
            _btn(x+100,y+327,242,"settings","НАСТРОЙКИ")
            _btn(x+362,y+327,242,"menu","В МАГАЗИН" if game.demo_id>=0 else "В АНГАР")
            _btn(x+100,y+398,242,"replay","ПОВТОР")
            _btn(x+362,y+398,242,"clean","ВЕРНУТЬ HUD" if game.hidden_ui else "СКРЫТЬ HUD")
        "end":
            lines=[game.reason,game.vehicle_name()+"    /    "+str(int(game.clock))+" с в воздухе","Очки   %d         Рекорд   %d         Награда   +%d G"%[game.score,game.best,game.reward]]
            if game.get("recovery"):
                lines[2]="Тренировка   /   Результат исходного боя сохранён"
            elif game.demo_id>=0:
                lines[2]="Пробный вылет     /     Без наград" if game.free_flight else "Пробный бой    /    %d очк.    /    Без наград"%game.score
            elif game.get("escort"):
                lines=[game.reason,game.escort.outcome(),"Награда   +%d G     +%d XP"%[game.reward,200 if game.reward>0 else 0]]
            elif game.director:
                lines=[game.reason,game.director.summary(),"Награда   +%d G     +%d XP"%[game.reward,game.director.xp if game.director.won else 0]]
            elif game.get("sector"):
                var m=game.sector
                lines=[game.reason,"Воздух   %d     /     Базы   %d из 4     /     Техника   %d"%[maxi(0,game.score-m.contribution),m.cleared,m.kills],"Очки   %d из 5        /        Награда   +%d G"%[game.score,game.reward]]
            elif game.arena:
                lines=[game.reason,"Базы  %d / 20      Очки  %d     Рекорд  %d"%[game.arena.cleared,game.score,game.range_best],"Награда  +%d G"%game.reward]
            elif game.trial:
                lines=[game.reason,"Ворота    %d / %d"%[game.trial.passed,game.trial.total],"Время    "+Graphics.format_time(game.trial.elapsed),"Личный рекорд    "+Graphics.format_time(game.course_times()[game.kind]),"Новый рекорд   /   +125 G   +50 XP" if game.trial_record else ("+125 G   +50 XP" if game.trial.done else "Попробуй ещё раз")]
                txt(x+38,y+364,game.trial.summary(),18,GOLD,600,false,628,ALIGN)
            _btn(x+35,y+390,191,"menu","В МАГАЗИН" if game.demo_id>=0 else "В АНГАР")
            if game.get("sortie") and game.sortie.live and not game.trial:
                _btn(x+199,y+305,306,"debrief","ЧЁРНЫЙ ЯЩИК")
            _btn(x+240,y+390,216,"replay","ПРОСМОТР")
            _btn(x+470,y+390,199,"again","ПРОДОЛЖИТЬ" if game.get("escort") and game.escort.can_retry() else game.up.story.again_label() if game.get("up")!=null and game.up.has("story") else "ЕЩЁ РАЗ",true)
        "pilots": lines=["В небе 20 компьютерных пилотов на пяти типах машин.","16 пилотов патрулируют отдельные сектора долины,","ещё четверо пересекают карту. Нажми «Карта» в полёте.","В радиусе 3 км видны до четырёх подписей бортов.","В свободном полёте можно выбрать строй ведомых."]
        "mail": lines=["После руления подними тягу и потяни ручку вниз.","Веди по небу. Возврат через 20 с или вручную.","W / S  тяга,  стрелки  тангаж и крен,  Q / E  рыскание.","G  шасси,  Z  закрылки,  X  пилотаж,  B  тормоз.","М  карта,  С  камера,  R  серия,  H  скрыть HUD."]
        "notice": lines=["Цель — набрать 5 очков за один вылет.","У имени пилота указаны модель и расстояние.","Цвет метки зависит от команды.","Звук и зелёная рамка подтверждают выбор.","Пулемёт   /   три попадания по боту дают очко."]
        "credits": lines=["Позывной   /   тестовая версия 1.7.1   /   Godot 4.7.2","F-15E и Су-57   ·   bohmerang   ·   CC BY-NC-SA 4.0","Cornhusker   ·   ПГГПУ   ·   CC BY 4.0","AH-64  ·  mgg8  ·  CC0      Ми-28НМ  ·  VTX  ·  CC BY-NC-SA 4.0","ENARXIS  ·  projecthermesuop  ·  CC BY 4.0  ·  окраска и LOD",
            "Missile  ·  Jarlan Perez, Poly by Google  ·  CC BY 3.0  ·  адаптация","Су-27  ·  Rhine_Lab_Muelsyse     Су-35  ·  Muhamad Mirza Arrafi","Обе модели  ·  CC BY 4.0  ·  адаптация для мобильной версии",
            "F14, Yak-38, B17, Pby  ·  manilov.ap  ·  CC BY 4.0  ·  адаптация","Onest, Noto Sans Display   ·   OFL     Lucide   ·   ISC     Godot   ·   MIT"]
    for i in lines.size():
        txt(x+36,y+(106+23*i if panel=="credits" else 132+48*i),lines[i],17 if panel=="credits" else 21,WHITE if i==0 else Color("cbd6e3"),550)
    if panel=="credits":
        var credits=preload("res://sortie/credits.gd")
        for i in credits.NAMES.size():
            var key:="source_"+str(i)
            var rect:=Rect2(x+30+i%4*163,y+328+i/4*46,155,42)
            _keycap(rect,key,credits.NAMES[i],false,16)
        _keycap(Rect2(x+176,y+424,352,44),"done","ГОТОВО",true)
    elif panel not in ["end","pause","loading","guide"]:
        _btn(x+176,y+391,352,"done","ГОТОВО",true)

func _key_at(pos:Vector2):
    for k in buttons:
        if buttons[k].has_point(pos): return k
    return ""

func _input(e):
    if not visible or panel=="loading" or is_instance_valid(editor): return
    if e is InputEventScreenTouch and e.canceled:
        if e.index==drag:
            down=""
            drag=-10
        return
    if panel in ["edit","promo"] and is_instance_valid(name_field) and name_field.visible:
        if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
            get_viewport().set_input_as_handled()
            back()
            return
        if e is InputEventKey or e is InputEventScreenDrag:return
        if (e is InputEventScreenTouch or e is InputEventMouseButton) and name_field.get_rect().has_point(e.position):
            drag=-10
            if e is InputEventScreenTouch and e.pressed:
                name_field.grab_focus()
                name_field.caret_column=name_field.text.length()
                if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
                    DisplayServer.virtual_keyboard_show(name_field.text,name_field.get_global_rect(),DisplayServer.KEYBOARD_TYPE_DEFAULT,name_field.max_length,name_field.caret_column)
            return
        if e is InputEventScreenTouch and e.pressed:name_field.release_focus()
    if e is InputEventKey and e.pressed and not e.echo:
        if e.keycode==KEY_ESCAPE:
            get_viewport().set_input_as_handled()
            back()
        if e.keycode==KEY_ENTER:
            if panel in ["","hangar"]:_click("start")
            elif panel=="plan":_click("launch")
        if e.keycode in [KEY_LEFT,KEY_RIGHT]:
            var dir:=1 if e.keycode==KEY_RIGHT else -1
            if panel=="hangar":_rotate_choice(dir)
            if panel=="shop" and not shop.confirm:shop.browse(self,dir)
            if panel=="academy":_click("step_ahead" if dir>0 else "step_back")
        return
    if e is InputEventMouseMotion or e is InputEventScreenDrag:
        if e is InputEventMouseMotion: hover=_key_at(e.position)
        if panel=="academy" and academy.example.active and down=="movie_seek" and drag==(-1 if e is InputEventMouseMotion else e.index):
            academy.example.scrub(self,e.position.x)
            return
        if drag==(-1 if e is InputEventMouseMotion else e.index) and down=="" and (panel in ["hangar","maintenance"] or (panel=="shop" and not shop.confirm) or (panel=="ops" and board16.tab==4)):
            _paint_requested=true
            yaw+=e.relative.x*.008
            if panel=="maintenance":history.elevation=clampf(history.elevation+e.relative.y*.004,.02,1.48)
            elif panel=="ops" and board16.tab==4 and board16.finish.focuses:
                board16.finish.elevation=clampf(board16.finish.elevation+e.relative.y*.002,-.23,.84)
            elif Fleet.rotor(display_plane.model_id):
                _turn_manual=true
                _angle_y=clampf(_angle_y+e.relative.y*.002,.05,.51)
            _show_tip=0.
        return
    if not (e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT)): return
    var index:int = e.index if e is InputEventScreenTouch else -1
    if e.pressed and drag==-10:
        drag=index
        _paint_requested=true
        down=_key_at(e.position)
        if panel=="academy" and academy.example.active and down=="movie_seek":
            academy.example.scrub(self,e.position.x)
        start=e.position
    elif (not e.pressed) and drag==index:
        drag=-10
        _paint_requested=true
        var k:String = _key_at(e.position)
        if down!="" and down==k and start.distance_to(e.position)<56: _click(k)
        down=""

func back():
    if panel=="handbook":
        handbook.action(self,"back")
        return
    if panel=="maintenance":
        history.close(self)
        return
    if panel=="academy":
        academy.close(self)
        return
    if panel=="ops":
        board16.back()
        return
    if panel=="plan" and not is_instance_valid(editor):
        deck.action(self,"back")
        _paint_requested=true
        return
    if panel=="shop":
        shop.close(self)
        _paint_requested=true
        return
    if panel=="plus":
        game.plus.close_panel()
        return
    _paint_requested=true
    if not is_instance_valid(editor) and panel=="advanced":
        panel="settings"
        return
    if is_instance_valid(editor):
        editor.back()
        return
    if panel in ["edit","promo"]:
        _leave_edit()
        return
    if panel in EXTRA:
        panel="events" if panel in ["contracts","courses"] else "settings"
        return
    if panel=="loading": return
    if panel=="end": game.to_menu()
    elif panel=="pause": game.resume()
    elif panel in ["settings","guide"] and game.paused: panel="pause"
    elif panel=="aircraft_info":panel="hangar"
    elif _from_hangar and panel!="hangar":
        panel="hangar"
        _from_hangar=false
    elif panel!="":
        panel=""
        _from_hangar=false
    game.save_state()

func _click(k:String):
    _paint_requested=true
    if panel=="hangar" and k in ["notice","mail","settings_top","profile_top","money_top"]:
        _from_hangar=true
    if game.sound.has_method("button"):game.sound.button(k,game)
    else:game.sound.cue("click")
    if panel=="loading":return
    if panel=="handbook":
        handbook.action(self,k)
        return
    if k=="handbook" and panel in ["plan","pause"]:
        handbook.open(self)
        return
    if panel=="maintenance":
        history.action(self,k)
        return
    if k=="history" and panel=="hangar":
        history.open(self)
        return
    if k=="debrief" and panel=="end" and game.sortie.live:
        editor=load("res://sortie/debrief.gd").new()
        editor.game=game
        editor.closed.connect(_layout_closed)
        add_child(editor)
        drag=-10
        queue_redraw()
        return
    if panel=="academy":
        academy.tap(self,k)
        return
    if k in ["academy","guide"]:
        academy.open(self)
        return
    if panel=="ops":
        board16.tap(k)
        return
    if k in ["ops","ops_live","ops_tasks"]:
        board16.open(self,5 if k=="ops_tasks" else 0,k=="ops_live")
        return
    if panel=="credits" and k.begins_with("source_"):
        OS.shell_open(preload("res://sortie/credits.gd").link(int(k.right(1))))
        return
    if panel=="plan" and k!="board":
        deck.action(self,k)
        return
    if panel=="promo":
        if k=="redeem":_apply_promo()
        elif k in ["back","done"]:_leave_edit()
        return
    if k=="promo" and panel in ["dossier","shop"] and not shop.confirm:
        _open_edit(true)
        drag=-10
        down=""
        return
    if panel=="shop":
        shop.tap(self,k)
        hover=""
        return
    if k=="shop":
        open_shop(maxi(3,game.vehicle_id()))
        return
    if k in ["shelf_left","shelf_right"]:
        shop.page=posmod(shop.page+(1 if k=="shelf_right" else -1),ceili(_owned().size()/3.))
        return
    if k=="plus":
        game.plus.present()
        return
    if k.begins_with("plus_"):
        game.plus.click(k)
        return
    if k.begins_with("adv_") and advanced:
        advanced.click(self,k)
        return
    if k.begins_with("region"):
        game.region=clampi(k.right(1).to_int(),0,4)
        if game.slalom or game.mission>=0:_choose_mode(1)
    if k.begins_with("sim"):game.simulation=clampi(k.right(1).to_int(),0,2)
    if k.begins_with("wing"):
        game.wing=clampi(k.right(1).to_int(),0,3)
        _choose_mode(1)
    if k in EXTRA:
        panel=k
        hover=""
        return
    if panel in EXTRA and _option(k):
        hover=""
        game.save_state()
        return
    match k:
        "start","escort":
            deck.open(self,5 if k=="escort" else -1)
            return
        "route_card":
            if game.can_resume_leg():
                deck.open(self,5)
                deck.action(self,"resume_leg")
        "operations":panel="operations"
        "selected_craft":panel="hangar"
        "again":
            if game.get("recovery"):
                game.sortie.live.samples.start(game)
                return
            if game.get("sortie") and not game.sortie.current.is_empty() and not game.escort:
                var active:Dictionary=game.sortie.current
                if active.has("series"):active=preload("res://sortie/scenario.gd").chapter(game.sortie,active.series)
                preload("res://sortie/scenario.gd").start(game,active)
                return
            if k=="again" and game.get("up")!=null and game.up.has("story"):game.up.story.again()
            panel="loading"
            game.launch(game.escort!=null,game.escort!=null and game.escort.can_retry())
        "back","done": back()
        "menu": game.to_menu()
        "settings","settings_top": panel="settings"
        "money_top","money","profile","profile_top","results","stats":
            panel="dossier"
            tab=3 if k in ["money","money_top"] else 2 if k=="results" else 1 if k=="stats" else 0
            offer=-1
        "clean":
            game.resume()
            game.action("clean")
        "maps","advanced":panel=k
        "layout","photo","replay","board","workshop","career":
            var folder:String={"layout":"flight/layout_editor","photo":"flight/photo","replay":"flight/replay","board":"missions/board","career":"career/hangar","workshop":"career/hangar"}[k]
            if k in ["photo","replay"] and game.phase!="menu":game.activate_preview(true)
            editor=load("res://"+folder+".gd").new()
            if k in ["workshop","career"]:editor.initial_page=int(k=="workshop")
            editor.game=game
            editor.closed.connect(_layout_closed)
            add_child(editor)
            drag=-10
        "tab0","tab1","tab2","tab3":
            tab=int(k.right(1))
            offer=-1
        "edit":_open_edit()
        "confirm_name":_save_edit()
        "fps0","fps1","fps2","fps3":
            game.fps_cap=Graphics.LIMITS[int(k.right(1))]
            game.apply_options()
        "grade0","grade1","grade2","grade3":
            game.quality=int(k.right(1))
            game.apply_options()
        "fps_show":game.show_fps=not game.show_fps
        "emblem0","emblem1","emblem2","emblem3","emblem4","emblem5":
            var b:=int(k.right(1))
            if panel=="edit":
                if b in game.badges_owned:
                    edit_badge=b
                    edit_error=""
                else:edit_error="Эта эмблема доступна в разделе «Эмблемы»"
            else:offer=b
        "equip":
            if offer>=0:
                if offer not in game.badges_owned and game.gold>=PRICES[offer]:
                    game.gold-=PRICES[offer]
                    game.badges_owned.append(offer)
                if offer in game.badges_owned: game.badge=offer
                offer=-1
        "events","banner":
            if panel=="" and k=="banner":deck.open(self)
            else:panel="events"
        "pilots","mail","credits","hangar": panel=k
        "notice":
            panel=k
            game.read_notice=true
        "dot0","dot1","dot2","dot3":_choose_mode(int(k.right(1)))
        "next","previous": game.practice_start=posmod(game.practice_start+(1 if k=="next" else -1),game.START_LABELS.size())
        "info":panel="aircraft_info"
        "jet_paint":
            var id:int=game.vehicle_id()
            if not Fleet.flanker(id):return
            var jet:Dictionary=game.service.airframes[id]
            for i in game.career.PAINT.size():
                var next:int=(jet.skin+1+i)%game.career.PAINT.size()
                if game.career.owns(0,next):
                    jet.skin=next
                    game.career.decorate(game,display_plane)
                    _paint_requested=true
                    break
        "plane0","plane1","plane2","plane3","plane4","plane5","plane6","plane7","plane8","plane9","plane10","plane11","plane12","plane13","plane14","plane15","plane16":
            var which:=int(k.trim_prefix("plane"))
            if panel=="hangar" and which==game.vehicle_id():
                panel="aircraft_info"
            else:
                _select(which)
                _show_tip=2.1
        "less0","more0": game.volume=clampf(game.volume+(.1 if k=="more0" else -.1),0.,1.)
        "less1","more1": game.handling=clampf(game.handling+(.1 if k=="more1" else -.1),.6,1.6)
        "switch2": game.assist=not game.assist
        "switch3": game.invert=not game.invert
    hover=""
    game.save_state()

func _mode()->int:
    if game.mission>=0:return 4
    if game.range_mode:return 3
    return 2 if game.slalom else int(game.free_flight)

func _choose_mode(i:int):
    game.mission=-1
    game.free_flight=i!=0
    game.slalom=i==2
    game.range_mode=i==3
    if i==2:game.region=0
    if i==3:
        if not Fleet.bomber(game.vehicle_id()):_select(0)
        game.practice_start=0
        game.contract=-1

func _layout_closed():
    _paint_requested=true
    if game.live_preview:game.activate_preview(false)
    if is_instance_valid(display_plane):game.career.decorate(game,display_plane)
    if game.mission>=0:
        game.range_mode=false
        if panel=="plan":
            deck.choice=4
            deck.region=game.region
    game.save_state()
    drag=-10
    down=""
    hover=""
    editor=null

func _field_rect():
    var promo:=panel=="promo"
    name_field.position=Vector2(cx-305,_promo_y()+98) if promo else Vector2(cx-393,cy-136)
    name_field.size=Vector2(392,66) if promo else Vector2(490,62)

func _promo_y()->float:
    return maxf(34.,cy-234.)

func _draw_promo():
    buttons.clear()
    draw_rect(Rect2(Vector2.ZERO,size),Color(.01,.02,.04,.74))
    var x:=cx-338.
    var y:=_promo_y()
    plate(Rect2(x,y,676,268),"",false,true)
    draw_line(Vector2(x+34,y),Vector2(x+121,y),GOLD,3.)
    txt(x+34,y+56,"ПРОМОКОД",30,GOLD,790,true)
    txt(x+265,y+53,shop.amount(game.gold)+"  G",22,WHITE,700,false,320,HORIZONTAL_ALIGNMENT_RIGHT)
    zone("back",Rect2(x+602,y+5,70,70))
    ico("x",x+636,y+44,27)
    draw_line(Vector2(x+34,y+76),Vector2(x+642,y+76),Color(.58,.68,.8,.29))
    if _promo_done:
        txt(x+34,y+147,"+ "+shop.amount(game.WELCOME_G)+" G",41,shop.GREEN,800,true)
        _keycap(Rect2(x+438,y+98,204,66),"done","ГОТОВО",true,22)
        txt(x+34,y+214,"Промокод активирован. Баланс пополнен.",20,WHITE,560)
    else:
        _keycap(Rect2(x+438,y+98,204,66),"redeem","АКТИВИРОВАТЬ",true,21)
        var message:=edit_error if not edit_error.is_empty() else "Код действует один раз для каждого пилота."
        txt(x+34,y+214,message,20,Color("ffab90") if edit_error!="" else SILVER,560)

func _apply_promo():
    if _promo_done or not is_instance_valid(name_field):return
    name_field.release_focus()
    if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):DisplayServer.virtual_keyboard_hide()
    edit_error=game.redeem_code(name_field.text)
    if edit_error=="":
        _promo_done=true
        name_field.hide()
        game.sound.cue("score")
    _paint_requested=true
    queue_redraw()

func _open_edit(promo:=false):
    _promo_from=panel
    _promo_done=false
    panel="promo" if promo else "edit"
    edit_badge=game.badge
    edit_error=""
    name_field=LineEdit.new()
    name_field.max_length=40 if promo else 14
    name_field.text="" if promo else game.callsign
    if promo:name_field.placeholder_text="Введи промокод"
    _field_rect()
    name_field.add_theme_font_override("font",_font(650))
    name_field.add_theme_font_size_override("font_size",29)
    name_field.add_theme_color_override("font_color",WHITE)
    name_field.add_theme_color_override("caret_color",GOLD)
    name_field.clear_button_enabled=true
    name_field.text_changed.connect(func(_value):
        edit_error=""
        _paint_requested=true
    )
    var style:=StyleBoxFlat.new()
    style.bg_color=INK
    style.border_color=SILVER
    style.border_width_bottom=2
    style.content_margin_left=17
    name_field.add_theme_stylebox_override("normal",style)
    add_child(name_field)
    name_field.text_submitted.connect(func(_value):
        if panel=="promo":_apply_promo()
        elif is_instance_valid(name_field):name_field.release_focus()
    )
    if promo and not OS.has_feature("mobile"):name_field.grab_focus()

func _leave_edit():
    if is_instance_valid(name_field):
        name_field.release_focus()
        name_field.queue_free()
        name_field=null
    if panel=="promo":
        if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):DisplayServer.virtual_keyboard_hide()
        panel=_promo_from
        _paint_requested=true
        edit_error=""
        return
    tab=0
    panel="dossier"

func _save_edit():
    if not is_instance_valid(name_field):return
    var sign_name:=name_field.text.strip_edges().left(14)
    if sign_name.is_empty():
        edit_error="Введи позывной"
        return
    game.callsign=sign_name
    game.badge=edit_badge
    _leave_edit()
    game.save_state()

func _crest(center:Vector2,index:int,diameter:float):
    Metal.badge(self,Rect2(center-Vector2.ONE*diameter*.5,Vector2.ONE*diameter),index)

func _wide():
    var x:=cx-491.
    var y:=cy-297.
    plate(Rect2(x,y,982,594),"",false,true)
    var titles:={"advanced":"ДОПОЛНИТЕЛЬНО","maps":"РАЙОН ПОЛЁТА","settings":"НАСТРОЙКИ","dossier":"ЛЁТНАЯ КНИЖКА","edit":"КАРТОЧКА ПИЛОТА","events":"РЕЖИМ ПОЛЁТА"}
    if panel in EXTRA:titles[panel]=TITLES[EXTRA.find(panel)]
    txt(x+36,y+51,titles[panel],29,GOLD,750,true)
    zone("back",Rect2(x+896,y+6,76,65))
    ico("x",x+934,y+37,28)
    draw_line(Vector2(x+36,y+72),Vector2(x+946,y+72),Color(.6,.73,.85,.23))
    if panel in EXTRA:
        _options(x,y)
        return
    match panel:
        "maps":_maps(x,y)
        "advanced":
            if not advanced:advanced=load("res://lobby/advanced.gd").new()
            advanced.draw(self,x,y)
        "settings":_controls(x,y)
        "events":_events(x,y)
        "edit":
            txt(x+98,y+143,"ПОЗЫВНОЙ     /     ДО 14 СИМВОЛОВ",17,SILVER)
            _crest(Vector2(x+755,y+186),edit_badge,145)
            txt(x+98,y+300,"ЭМБЛЕМА",17,SILVER)
            for i in 6:
                var px:=x+98+134*i
                plate(Rect2(px,y+319,116,111),"emblem"+str(i),edit_badge==i)
                _crest(Vector2(px+58,y+369),i,64)
                if i not in game.badges_owned:txt(px,y+423,"%d G"%PRICES[i],16,GOLD,650,false,116,ALIGN)
            txt(x+98,y+483,edit_error,18,GOLD)
            _btn(x+98,y+507,216,"done","ОТМЕНА")
            _btn(x+574,y+507,308,"confirm_name","СОХРАНИТЬ",true)
        "dossier":
            _btn(x+315,y+9,145,"photo","АЛЬБОМ")
            _btn(x+470,y+9,148,"career","КАРЬЕРА")
            txt(x+629,y+48,"%d XP     /     %d G"%[game.xp,game.gold],21,GOLD,700,false,243,HORIZONTAL_ALIGNMENT_RIGHT)
            for i in 4:
                _keycap(Rect2(x+36+i*230,y+90,220,60),"tab"+str(i),TABS[i],i==tab,21,["users-round","calendar-days","trophy","medal"][i])
            match tab:
                0:_stats(x,y)
                1:_history(x,y)
                2:_medals(x,y)
                3:_collection(x,y)

func _controls(x:float,y:float):
    var l:=x+36.
    var r:=x+514.
    txt(l,y+112,"ГРАФИКА",18,GOLD)
    txt(r,y+112,"ЗВУК И УПРАВЛЕНИЕ",18,GOLD)
    for i in 4:
        _btn(l+i*110,y+134,103,"grade"+str(i),Graphics.NAMES[i],game.quality==i)
        _btn(l+i*110,y+286,103,"fps"+str(i),str(Graphics.LIMITS[i]),game.fps_cap==Graphics.LIMITS[i])
    var dims:=Graphics.dimensions(game.quality,get_window().size)
    txt(l,y+218,"%d × %d   ·   "%[dims.x,dims.y]+["Экономия заряда","Баланс","Повышенная чёткость","Высокая нагрузка"][game.quality],17,SILVER)
    txt(l,y+266,"ЛИМИТ КАДРОВ  /  FPS",18,GOLD)
    txt(l,y+375,"Частота зависит от экрана и мощности устройства.",17,SILVER)
    _btn(l,y+403,433,"fps_show","СЧЁТЧИК FPS     "+("ВКЛ" if game.show_fps else "ВЫКЛ"),game.show_fps)
    for i in 2:
        var top:=y+134+i*66
        txt(r,top+34,["Громкость","Чувствительность"][i],21)
        _btn(r+212,top,60,"less"+str(i),"−")
        txt(r+272,top+34,"%d%%"%roundi(100.*(game.volume if i==0 else game.handling)),21,WHITE,600,false,100,ALIGN)
        _btn(r+372,top,60,"more"+str(i),"+")
    for i in 2:
        var on:bool=game.assist if i==0 else game.invert
        txt(r,y+325+68*i,["Помощь пилоту","Инверсия тангажа"][i],21)
        _btn(r+279,y+289+68*i,153,"switch"+str(i+2),"ВКЛ" if on else "ВЫКЛ",on)
    _btn(r,y+430,432,"layout","РАЗМЕР И ПОЛОЖЕНИЕ КНОПОК",true)
    _btn(l,y+513,210,"instruments","ПРИБОРЫ")
    _btn(l+223,y+513,210,"tune","ВЕРТОЛЁТ" if Fleet.rotor(game.vehicle_id()) else "САМОЛЁТ")
    _btn(r,y+513,210,"weather","ПОГОДА")
    _btn(r+222,y+513,210,"done","ГОТОВО")
    _btn(x+677,y+9,189,"mix","МИКШЕР")
    _btn(x+375,y+9,290,"advanced","ДОПОЛНИТЕЛЬНО",true)

func _maps(x:float,y:float):
    if cards.is_empty():
        for i in 5:cards.append(REG.card(i))
    txt(x+38,y+111,"60 × 60 КМ    /    ТРИ АЭРОДРОМА В КАЖДОМ РЕГИОНЕ",17,SILVER)
    for i in 5:
        var px:=x+36+184*i
        var hot:bool=game.region==i
        var box:=Rect2(px,y+132,172,184)
        plate(box,"region"+str(i),hot,true)
        var r:=Rect2(px+6,y+138,160,130)
        if cards[i]:draw_texture_rect(cards[i],r,false)
        fade(r,Color(INK,0.),Color(INK,.64))
        if hot:ico("check",px+145,y+248,24,GOLD)
        txt(px,y+299,REG.NAMES[i],20,GOLD if hot else WHITE,700,true,172,ALIGN)
    txt(x+37,y+366,"Модель полёта",20,SILVER)
    for i in 3:_btn(x+235+i*240,y+331,230,"sim"+str(i),["Классика","С помощью","Симуляция"][i],game.simulation==i)
    txt(x+37,y+442,"Свободный полёт",20,SILVER)
    for i in 4:_btn(x+235+i*180,y+407,170,"wing"+str(i),["Один","Клин","Пеленг","Ромб"][i],game.wing==i and _mode()==1)
    txt(x+40,y+495,["Прежнее управление без расхода топлива.","Поддержка пилота, ветер и расход топлива.","Более строгая физика и влияние погоды."][game.simulation],17,SILVER)
    _btn(x+36,y+514,270,"events","РЕЖИМЫ")
    _btn(x+320,y+514,290,"board","МИССИИ")
    _btn(x+676,y+514,270,"done","ВЫБРАТЬ",true)

func _events(x:float,y:float):
    var mode:=_mode()
    for i in 4:
        var top:=y+86+i*79
        plate(Rect2(x+36,top,910,71),"dot"+str(i),mode==i)
        ico(["plane","compass","trophy","warehouse"][i],x+85,top+36,34,GOLD if mode==i else SILVER)
        txt(x+134,top+30,["Воздушное превосходство","Свободный полёт","Горный слалом","Военные базы"][i],22)
        txt(x+134,top+55,["20 ботов на всей карте. Набери 5 очков за вылет.","Исследуй район, летай в строю и отрабатывай фигуры.","Альпы. Пройди ворота по порядку, время идёт с первых ворот.","20 баз. Выбери ФАБ перед вылетом. Пополнение на своём аэродроме."][i],17,SILVER)
        if mode==i:ico("check",x+899,top+35,26,GOLD)
    _btn(x+665,y+9,222,"board","МИССИИ",mode==4)
    match mode:
        0:txt(x+41,y+464,"Старт из ангара    /    3 попытки",21,SILVER)
        1:
            txt(x+41,y+467,"Место старта",21,SILVER)
            _btn(x+225,y+430,68,"previous","‹")
            txt(x+294,y+466,game.START_LABELS[game.practice_start],20,WHITE,650,false,256,ALIGN)
            _btn(x+553,y+430,68,"next","›")
        2:
            txt(x+41,y+449,"Рекорд  /  %s      %s"%[game.vehicle_name(),Graphics.format_time(game.course_times()[game.kind])],22,GOLD)
            txt(x+41,y+481,"Следующие ворота отмечены золотым. Финиш даёт 125 G и 50 XP.",18,SILVER)
        3:
            txt(x+41,y+446,"Рекорд  %d / 8     ·     "%game.range_best+game.vehicle_name()+"     ·     "+REG.NAMES[game.region],20,GOLD)
            txt(x+41,y+479,"Сброс доступен в полёте. Очки дают за разрушенные базы.",18,SILVER)
        4:txt(x+41,y+462,"Миссия  /  "+CATALOG.MISSIONS[game.mission][0],21,GOLD)
    _btn(x+463,y+513,196,"maps","КАРТЫ")
    if mode==1:
        var choice:String="ЗАДАНИЯ" if game.contract<0 else game.Expedition.LIST[game.contract][0].to_upper()
        _btn(x+36,y+513,418,"contracts",choice)
    if mode==2:_btn(x+36,y+513,418,"courses","ТРАССА  /  "+game.TimeTrial.COURSES[game.course])
    _btn(x+675,y+513,271,"done","ВЫБРАТЬ",true)

func _stats(x:float,y:float):
    var rec=game.records
    plate(Rect2(x+36,y+171,288,385))
    _crest(Vector2(x+180,y+264),game.badge,129)
    txt(x+44,y+373,game.callsign,25,WHITE,700,false,272,ALIGN)
    txt(x+44,y+409,"Ур. %d     ·     %d / 100 XP"%[1+int(game.xp/100.),game.xp%100],18,SILVER,600,false,272,ALIGN)
    draw_rect(Rect2(x+76,y+432,208,6),INK)
    draw_rect(Rect2(x+76,y+432,208*(game.xp%100)/100.,6),GOLD)
    _btn(x+56,y+478,248,"edit","ИЗМЕНИТЬ",true)
    var stats:=[["Налёт","%d ч %02d мин"%[int(game.total/3600.),int(game.total/60.)%60]],["Расстояние","%.1f км"%(rec.distance/1000.)],["Макс. скорость","%d км/ч"%rec.max_speed],["Высота над землёй","%d м"%rec.max_altitude],["Петли  /  Бочки  /  Колокола","%d   /   %d   /   %d"%[rec.loops,rec.rolls,rec.bells]],["Посадки",str(rec.landings)],["Победы  /  Рекорд","%d   /   %d"%[game.wins,game.best]],["Финиши в слаломе",str(game.trial_wins)]]
    for i in stats.size():
        var px:=x+351+(i%2)*304
        var py:=y+172+int(i/2.)*99
        fade(Rect2(px,py,291,86),Color("43547344"),Color("43547311"),false)
        txt(px+16,py+28,stats[i][0],17,SILVER)
        txt(px+16,py+64,stats[i][1],25,WHITE,650)

func _history(x:float,y:float):
    var cols:=[42,140,331,464,624,806]
    for i in cols.size():
        txt(x+cols[i],y+196,["ДАТА","МАШИНА","ВРЕМЯ","ДИСТАНЦИЯ","СКОРОСТЬ","ВЫСОТА"][i],16,GOLD)
    if game.records.recent.is_empty():
        ico("plane",cx,cy-24,67,SILVER)
        txt(x+20,cy+54,"Здесь будут последние восемь вылетов",23,SILVER,600,false,942,ALIGN)
    for j in game.records.recent.size():
        var entry:Dictionary=game.records.recent[j]
        var top:float=y+237+43*j
        var data:=[entry.date,Fleet.NAMES[entry.get("airframe",entry.kind)],"%d:%02d"%[int(entry.seconds/60.),int(entry.seconds)%60],"%.1f км"%(entry.distance/1000.),"%d км/ч"%entry.max_speed,"%d м"%entry.max_altitude]
        draw_line(Vector2(x+36,top-28),Vector2(x+946,top-28),Color("a9bdd72c"))
        for i in cols.size():txt(x+cols[i],top,str(data[i]),19,WHITE if i>0 else SILVER)

func _medals(x:float,y:float):
    var medals:Array=game.records.medals()
    for i in medals.size():
        var m:Dictionary=medals[i]
        var px:=x+36+i%2*462
        var py:=y+165+int(i/2.)*101
        plate(Rect2(px,py,448,91),"",m.earned)
        ico("medal" if m.earned else "trophy",px+34,py+45,31,GOLD if m.earned else SILVER)
        txt(px+64,py+36,m.title,20,WHITE,650)
        txt(px+221,py+36,"+%d XP   +%d G"%[m.xp,m.gold],16,GOLD,600,false,207,HORIZONTAL_ALIGNMENT_RIGHT)
        txt(px+64,py+66,m.description,17,SILVER)

func _collection(x:float,y:float):
    for i in 6:
        var px:=x+36+i*154
        plate(Rect2(px,y+188,139,220),"emblem"+str(i),offer==i or (offer<0 and i==game.badge))
        _crest(Vector2(px+69,y+258),i,123)
        txt(px,y+352,SIGNS[i],19,WHITE,650,false,139,ALIGN)
        var state:String="Выбрано" if i==game.badge else "В наличии" if i in game.badges_owned else "%d G"%PRICES[i]
        txt(px,y+386,state,16,GOLD,600,false,139,ALIGN)
    txt(x+40,y+464,"Зарабатывай G за вылеты, слалом и награды.",19,SILVER)
    _keycap(Rect2(x+40,y+496,290,54),"promo","ВВЕСТИ ПРОМОКОД",false,19,"coins")
    if offer>=0 and offer!=game.badge:
        if offer in game.badges_owned or game.gold>=PRICES[offer]:
            _btn(x+540,y+496,406,"equip","ПРИМЕНИТЬ" if offer in game.badges_owned else "ОТКРЫТЬ ЗА %d G"%PRICES[offer],true)
        else:
            txt(x+540,y+533,"Нужно ещё %d G"%(PRICES[offer]-game.gold),21,GOLD)

func _options(x:float,y:float):
    if panel=="contracts":
        for i in 10:
            var data:Array=game.Expedition.LIST[i]
            var left_col:=x+34+463*(i%2)
            var top:=y+91+int(i/2.)*84
            plate(Rect2(left_col,top,450,75),"set"+str(i),game.contract==i)
            txt(left_col+14,top+30,data[0],20)
            var price:String="ПРОЙДЕНО" if i in game.fulfilled else "+%d XP   +%d G"%[data[2],data[3]]
            txt(left_col+234,top+30,price,15,GOLD,600,false,199,HORIZONTAL_ALIGNMENT_RIGHT)
            txt(left_col+14,top+58,data[1],16,SILVER)
        _btn(x+36,y+519,273,"reset_extra","БЕЗ ЗАДАНИЯ",game.contract<0)
        txt(x+334,y+552,"Награда за первое выполнение",17,SILVER)
    elif panel=="courses":
        for i in 6:
            var px:=x+36+461*(i%2)
            var py:=y+106+int(i/2.)*130
            plate(Rect2(px,py,446,111),"set"+str(i),game.course==i)
            txt(px+22,py+42,game.TimeTrial.COURSES[i],23,WHITE,700,true)
            txt(px+22,py+82,game.TimeTrial.DETAILS[i],18,SILVER)
            if game.course==i:ico("check",px+401,py+39,27,GOLD)
            var best:Array=game.records_time if i==0 else game.course_bests.get(i,[0.,0.,0.])
            txt(px+266,py+82,Graphics.format_time(best[game.kind]),18,GOLD,650,false,154,HORIZONTAL_ALIGNMENT_RIGHT)
        txt(x+38,y+553,"Лучшее время на "+game.vehicle_name(),19,SILVER)
    else:
        var names:Array=game.HUD.OPTIONS
        var hint_text:="Скорость в км/ч    •    Высота в метрах    •    Вертикальная скорость в м/с"
        if panel=="weather":
            names=load("res://weather/scenarios.gd").NAMES
            hint_text="Сценарий применяется к текущему и следующим вылетам"
        if panel=="tune":
            names=game.Settings.LABELS.duplicate()
            hint_text=game.vehicle_name()+"    /    Настройки для выбранного самолёта"
            if Fleet.rotor(game.vehicle_id()):
                names[8]="Ручной режим при старте"
                names[9]="Педали без автодоворота"
                hint_text=game.vehicle_name()+"    /    Настройки для выбранного вертолёта"
        if panel=="mix":
            names=game.sound.LABELS
            hint_text="Громкость «Риты» и переговоров регулирует канал «Сигналы»"
        txt(x+38,y+111,hint_text,18,SILVER)
        for i in names.size():
            var px:=x+36+462*int(i/5.)
            var py:=y+135+74*(i%5)
            if panel=="mix":
                px=x+36+462*int(i/4.)
                py=y+156+85*(i%4)
            if panel=="weather" or panel=="instruments" or (panel=="tune" and i>=8):
                var active:bool=game.weather==i if panel=="weather" else game.instruments[i] if panel=="instruments" else game.profile()[i]>0
                plate(Rect2(px,py,447,61),"set"+str(i),active)
                txt(px+23,py+39,names[i],20,WHITE)
                if active:ico("check",px+404,py+30,28,GOLD)
                elif panel!="weather":txt(px+356,py+38,"ВЫКЛ",16,SILVER)
            else:
                var val:String="%d%%"%roundi(100.*game.mix_values[i]) if panel=="mix" else str(game.profile()[i])+("°" if i==7 else "%")
                txt(px,py+35,names[i],18)
                _btn(px+237,py,58,"dec"+str(i),"−")
                txt(px+300,py+35,val,20,GOLD,650,false,84,ALIGN)
                _btn(px+389,py,58,"inc"+str(i),"+")
        if panel=="mix":
            _btn(x+36,y+519,160,"reset_extra","СБРОС")
            _btn(x+208,y+519,275,"radio_toggle","ПЕРЕГОВОРЫ   "+("ВКЛ" if game.radio_on else "ВЫКЛ"),game.radio_on)
            _btn(x+496,y+519,242,"rita_toggle","РИТА   "+("ВКЛ" if game.rita_on else "ВЫКЛ"),game.rita_on)
            _btn(x+751,y+519,195,"done","ГОТОВО",true)
            return
        _btn(x+36,y+519,252,"reset_extra","СБРОС РАЗДЕЛА")
    _btn(x+684,y+519,262,"done","ГОТОВО",true)

func _option(key:String)->bool:
    if key in ["back","done"]:return false
    var i:=key.right(1).to_int()
    var reset:=key=="reset_extra"
    var direction:=1 if key.begins_with("inc") else -1
    match panel:
        "contracts":game.contract=-1 if reset else i
        "courses":game.course=i
        "weather":
            game.weather=0 if reset else i
            if is_instance_valid(game.climate):game.climate.select(game.weather)
        "instruments":
            if reset:
                game.instruments.fill(false)
                game.instruments[0]=true
            else:game.instruments[i]=not game.instruments[i]
        "mix":
            if key=="radio_toggle":
                game.radio_on=not game.radio_on
                return true
            if key=="rita_toggle":
                game.rita_on=not game.rita_on
                return true
            if reset:
                game.mix_values.fill(1.)
                game.radio_on=true
                game.rita_on=true
            else:game.mix_values[i]=clampf(game.mix_values[i]+direction*.1,0.,1.)
            game.sound.apply_mix(game.mix_values)
            if not reset:game.sound.preview(i)
        "tune":
            var tune:Array=game.profile()
            if reset:game.tuning.erase(game.vehicle_id())
            elif i>=8:tune[i]=1-tune[i]
            else:tune[i]=clampi(tune[i]+direction*game.Settings.STEP[i],game.Settings.MINIMUM[i],game.Settings.MAXIMUM[i])
            game.controls.reset(game.profile())
            if game.get("player") and game.player.is_rotor():
                game.player.rotor.independent_pedals=bool(game.profile()[9])
    return true
