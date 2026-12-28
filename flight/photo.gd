extends Control
## Photo session never writes to the aircraft. Color grading happens inside
## the flight viewport only, so a saved image has no controls or guides.
signal closed
const FONT=preload("res://fonts/NotoSansDisplay.ttf")
const GOLD:=Color("ffd093")
var DIR:=preload("res://career/profiles.gd").dir()+"photos"
const FILTERS:=["Оригинал","Монохром","Плёнка","Лёд","Дуотон"]
const TOOLS:=["Дистанция","Объектив","Наклон","Экспозиция","Высота"]
var game
var _pose:Transform3D
var _lens:float
var _visible_gates:=false
var _filter:ColorRect
var _grade:ShaderMaterial
var _angle:=0.
var _rise:=.18
var _preset:=0
var _values:=[31.,48.,0.,0.,0.]
var _tool:=0
var _style:=0
var _zones:Dictionary={}
var _finger:=-100
var _key:=""
var _last:=Vector2.ZERO
var _grid:=false
var _hide:=false
var _files:=PackedStringArray()
var _index:=-1
var _image:Texture2D
var _note:=""
var _time:=0.
var _busy:=false
var _deleting:=false
var _gallery_only:=false

func _ready():
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter=Control.MOUSE_FILTER_STOP
    _gallery_only=game.phase=="menu"
    _refresh()
    if _gallery_only:
        _album(0)
        return
    _pose=game.camera.transform
    _lens=game.camera.fov
    game.hud.hide()
    if game.trial:
        _visible_gates=game.trial.visible
        game.trial.hide()
    _filter=ColorRect.new()
    _grade=ShaderMaterial.new()
    _grade.shader=preload("res://flight/color.gdshader")
    _filter.material=_grade
    _filter.mouse_filter=Control.MOUSE_FILTER_IGNORE
    game.surface.add_child(_filter)
    _filter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _update_camera()

func _update_camera():
    var camera:Camera3D=game.camera
    var focus:Vector3=game.player.position+Vector3.UP*(2.2+_values[4])
    var dir:=Vector3(sin(_angle)*cos(_rise),sin(_rise),cos(_angle)*cos(_rise))
    var pos:Vector3=focus+game.player.basis*dir*_values[0]
    pos.y=maxf(pos.y,game._ground(pos)+1.2)
    camera.position=pos
    if pos.distance_squared_to(focus)>.001:
        camera.look_at(focus,Vector3.UP if absf((pos-focus).normalized().y)<.999 else Vector3.RIGHT)
    camera.rotate_object_local(Vector3.BACK,deg_to_rad(_values[2]))
    camera.fov=_values[1]
    camera.reset_physics_interpolation()
    _grade.set_shader_parameter("effect",_style)
    _grade.set_shader_parameter("ev",_values[3])
    _filter.visible=_style!=0 or not is_zero_approx(_values[3])
    queue_redraw()

func _refresh():
    DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
    _files=PackedStringArray()
    for file in DirAccess.get_files_at(DIR):
        if file.begins_with("flight-") and file.ends_with(".jpg"):_files.append(file)
    _files.sort()
    _files.reverse()

func _album(n:int):
    _deleting=false
    _index=posmod(n,_files.size()) if not _files.is_empty() else 0
    _image=null
    if not _files.is_empty():
        var img:=Image.load_from_file(DIR+"/"+_files[_index])
        if img!=null:_image=ImageTexture.create_from_image(img)
    queue_redraw()

func _save():
    if _busy:return
    _busy=true
    await RenderingServer.frame_post_draw
    if not is_inside_tree() or is_queued_for_deletion():return
    var im:Image=game.surface.get_texture().get_image()
    var name_tag:="flight-%d-%d.jpg"%[int(Time.get_unix_time_from_system()),Time.get_ticks_msec()]
    if im and im.save_jpg(DIR+"/"+name_tag,.95)==OK:
        _note="Снимок в альбоме   /   %d × %d"%[im.get_width(),im.get_height()]
        _refresh()
        game.sound.cue("click")
    else:_note="Не удалось записать файл"
    _time=2.
    _busy=false
    queue_redraw()

func _process(dt):
    if _time>0.:
        _time-=dt
        if _time<=0:queue_redraw()

func back():
    if is_queued_for_deletion():return
    if _hide:
        _hide=false
        queue_redraw()
        return
    if _index>=0 and not _gallery_only:
        _index=-1
        _image=null
        queue_redraw()
        return
    if not _gallery_only:
        game.camera.transform=_pose
        game.camera.fov=_lens
        game.camera.reset_physics_interpolation()
        if game.trial:game.trial.visible=_visible_gates
        _filter.hide()
        _filter.queue_free()
        game.hud.show()
    queue_free()
    closed.emit()

func _do(key:String):
    if key=="back":back();return
    if _index>=0:
        if key=="next":_album(_index+1)
        if key=="prev":_album(_index-1)
        if key=="delete" and not _files.is_empty():
            if _deleting:
                DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR+"/"+_files[_index]))
                _refresh()
                _album(mini(_index,maxi(0,_files.size()-1)))
            else:_deleting=true
        queue_redraw()
        return
    match key:
        "album":_album(0)
        "preset":
            _preset=(_preset+1)%5
            _angle=[0.,-.81,PI,1.57,.14][_preset]
            _rise=[.18,.15,.09,.04,1.46][_preset]
        "tool":_tool=(_tool+1)%5
        "plus","minus":
            var step:float=[3.,4.,5.,.25,.5][_tool]
            _values[_tool]=clampf(_values[_tool]+step*(1 if key=="plus" else -1),[12.,12.,-90.,-2.,-7.][_tool],[160.,96.,90.,2.,14.][_tool])
        "filter":_style=(_style+1)%5
        "grid":_grid=not _grid
        "clean":_hide=true
        "save":_save()
    _update_camera()

func _hit(p:Vector2)->String:
    for key in _zones:
        if _zones[key].has_point(p):return key
    return ""

func _input(e):
    if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:
        back()
        get_viewport().set_input_as_handled()
        return
    var mouse:=e is InputEventMouseButton or e is InputEventMouseMotion
    if not mouse and not (e is InputEventScreenTouch or e is InputEventScreenDrag):return
    var id:int=-1 if mouse else e.index
    if e is InputEventMouseMotion or e is InputEventScreenDrag:
        if id==_finger and _key=="" and _index<0 and not _hide:
            var delta:Vector2=e.position-_last
            _angle-=delta.x*.006
            _rise=clampf(_rise+delta.y*.006,-1.53,1.53)
            _last=e.position
            _update_camera()
        return
    if e.pressed and _finger==-100:
        _finger=id
        _last=e.position
        _key=_hit(_last)
    elif not e.pressed and id==_finger:
        _finger=-100
        if _hide:
            _hide=false
            queue_redraw()
        elif _key!="" and _hit(e.position)==_key:_do(_key)
    get_viewport().set_input_as_handled()

func _button(x:float,y:float,w:float,key:String,label:String,on:=false):
    var rect:=Rect2(x,y,w,56)
    if key!="":_zones[key]=rect
    draw_rect(rect,Color("422e1dea") if on else Color("0d1522e5"))
    draw_rect(rect,GOLD if on else Color("9bb9d192"),false,1.3)
    draw_string(FONT,Vector2(x,y+35),label,HORIZONTAL_ALIGNMENT_CENTER,w,20,GOLD if on else Color.WHITE)

func _draw():
    _zones.clear()
    if _hide:return
    var x:=size.x*.5
    var bottom:=size.y-88
    if _index>=0:
        draw_rect(Rect2(Vector2.ZERO,size),Color("070b10"))
        if _image:
            var dims:=_image.get_size()
            dims*=minf(size.x/dims.x,size.y/dims.y)
            draw_texture_rect(_image,Rect2((size-dims)*.5,dims),false)
            _button(x-209,bottom,77,"prev","‹")
            _button(x-117,bottom,234,"","%d  /  %d"%[_index+1,_files.size()])
            _button(x+132,bottom,77,"next","›")
            _button(x+334,32,220,"delete","Подтвердить" if _deleting else "Удалить",_deleting)
        else:_button(x-210,bottom,420,"","В альбоме пока нет снимков")
        _button(x-554,32,160,"back","Назад")
        return
    if _grid:
        for i in [1,2]:
            draw_line(Vector2(size.x*i/3.,0),Vector2(size.x*i/3.,size.y),Color(1,1,1,.46),1.2)
            draw_line(Vector2(0,size.y*i/3.),Vector2(size.x,size.y*i/3.),Color(1,1,1,.46),1.2)
    _button(x-554,32,154,"back","Назад")
    _button(x-385,32,153,"preset","Ракурс")
    _button(x-217,32,144,"grid","Сетка",_grid)
    _button(x+168,32,180,"clean","Скрыть меню")
    _button(x+363,32,191,"album","Альбом   "+str(_files.size()))
    _button(x-554,bottom,78,"minus","−")
    _button(x-463,bottom,297,"tool",TOOLS[_tool]+"    "+str(_values[_tool]))
    _button(x-153,bottom,78,"plus","+")
    _button(x-61,bottom,304,"filter","Цвет    /    "+FILTERS[_style])
    _button(x+257,bottom,297,"save","Сделать снимок",true)
    if _time>0.:_button(x-230,109,460,"",_note,true)
