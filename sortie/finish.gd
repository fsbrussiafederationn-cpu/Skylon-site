extends RefCounted
## Paint imports are private to the local pilot. Config entries contain no
## arbitrary file paths, so an imported profile cannot read a different file.
const Profiles=preload("res://career/profiles.gd")
const Fleet=preload("res://fleet/catalog.gd")
const PaintShader=preload("res://sortie/skin.gdshader")
const Cutaway=preload("res://sortie/cutaway.gd")
const NAMES:=["Баки","Приводы","Радиостанция","Защита кабины","Электрика","Двигатель"]
const STUDY=preload("res://sortie/section.gdshader")
const GLASS=preload("res://sortie/shell.gdshader")
const NOTES:=[
    "Пробоина вызывает утечку топлива. Протектор сокращает время утечки.",
    "При повреждении приводов самолёт медленнее реагирует на ручку.",
    "Повреждение радиостанции уменьшает дальность обзора.",
    "Защита кабины уменьшает урон от повторных попаданий.",
    "При отказе электрики отключаются приборы наблюдения.",
    "Пожар снижает тягу. Для тушения открой бортовые системы."]
const MAX_FILE:=6291456
var selected:=0
var saved:={}
var modules:Array[Node3D]=[]
var dialogs:FileDialog
var info:=""
var focuses:=false
var elevation:=.353
var anchors:=PackedVector3Array()

static func _path(id:int)->String:
    return Profiles.dir()+"paint%02d.webp"%id

static func exists(g,id:int)->bool:
    return g.sortie.data.paint.get(id,false)==true and FileAccess.file_exists(_path(id))

static func paint(g,model):
    var id:int=model.model_id
    if not exists(g,id):return
    var path:=_path(id)
    var hash:String=path+str(FileAccess.get_modified_time(path))
    if hash!=g.sortie._preview_hash or not g.sortie._preview_texture:
        var img:=Image.load_from_file(path)
        if not img or img.is_empty():return
        img.generate_mipmaps()
        g.sortie._preview_texture=ImageTexture.create_from_image(img)
        g.sortie._preview_hash=hash
    var mat:=ShaderMaterial.new()
    mat.shader=PaintShader
    mat.set_shader_parameter("fabric",g.sortie._preview_texture)
    mat.set_shader_parameter("span",maxf(2.5,minf(Fleet.SPAN[id],Fleet.LENGTH[id])*.54))
    for obj in model._visual.find_children("*","MeshInstance3D",true,false):
        var label:String=String(obj.name).to_lower()
        if not obj.mesh or obj.mesh.get_aabb().size.length()<2.3:continue
        if label.contains("glass") or label.contains("pilot") or label.contains("spin") or label.contains("rotor") or label.contains("glow") or label.contains("wheel") or label.contains("cockpit"):continue
        obj.material_overlay=mat

func import_paint(g,id:int,path:String)->String:
    if id<0 or id>=Fleet.COUNT or not g.owns_vehicle(id):return "Выбери купленный самолёт"
    var f=FileAccess.open(path,FileAccess.READ)
    if not f or f.get_length()>MAX_FILE:return "Выбери PNG или JPEG до 6 МБ"
    var source:=f.get_buffer(f.get_length())
    f.close()
    if source.size()<24:return "Неполное изображение"
    var img=Image.new()
    var err:=ERR_INVALID_DATA
    if source[0]==137 and source[1]==80:
        var w:=source[16]<<24 | source[17]<<16 | source[18]<<8 | source[19]
        var h:=source[20]<<24 | source[21]<<16 | source[22]<<8 | source[23]
        if maxi(w,h)>4096 or mini(w,h)<2:return "Допустимый размер от 2 до 4096 пикселей"
        err=img.load_png_from_buffer(source)
    elif source[0]==255 and source[1]==216:
        if not _valid_jpeg(source):return "JPEG до 4096 пикселей по стороне"
        err=img.load_jpg_from_buffer(source)
    if err!=OK or img.is_empty():return "Не удалось открыть PNG или JPEG"
    if maxi(img.get_width(),img.get_height())>1024:
        var k:=1024./maxi(img.get_width(),img.get_height())
        img.resize(maxi(1,int(k*img.get_width())),maxi(1,int(k*img.get_height())),Image.INTERPOLATE_LANCZOS)
    var output:=img.save_webp_to_buffer(true,.92)
    if output.is_empty() or Profiles._atomic(_path(id),output)!=OK:return "Ошибка записи во внутреннюю память"
    g.sortie._preview_hash=""
    g.sortie.data.paint[id]=true
    return "Окраска установлена" if g.save_state()==OK else "Проверь свободное место"

func _valid_jpeg(b:PackedByteArray)->bool:
    var j:=2
    while j+9<b.size():
        if b[j]!=255:return false
        if b[j+1]==255:
            j+=1
            continue
        if b[j+1] in [192,193,194]:
            var x:=b[j+7]*256+b[j+8]
            var y:=b[j+5]*256+b[j+6]
            return mini(x,y)>=2 and maxi(x,y)<=4096
        var n:=b[j+2]*256+b[j+3]
        if n<2:return false
        j+=n+2
    return false

func picker(s,id:int):
    if is_instance_valid(dialogs):return
    var d:=FileDialog.new()
    dialogs=d
    d.access=FileDialog.ACCESS_FILESYSTEM
    d.file_mode=FileDialog.FILE_MODE_OPEN_FILE
    d.use_native_dialog=DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)
    d.title="Камуфляж   /   PNG или JPEG"
    d.add_filter("*.png,*.jpg,*.jpeg","Изображения")
    d.current_dir=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
    d.file_selected.connect(func(path):
        info=import_paint(s.game,id,path)
        s._select(id)
        s._paint_requested=true
        d.queue_free())
    d.canceled.connect(d.queue_free)
    s.add_child(d)
    d.popup_centered_ratio(.89)

func xray(model):
    close()
    focuses=true
    var translucent=ShaderMaterial.new()
    translucent.shader=GLASS
    for o in model._visual.find_children("*","GeometryInstance3D",true,false):
        saved[o]=[o.material_override,o.material_overlay]
        o.material_override=translucent
        o.material_overlay=null
    elevation=.353
    var layout=Cutaway.new(model.model_id)
    for i in NAMES.size():
        var mat:=ShaderMaterial.new()
        mat.shader=STUDY
        var kit=layout.build(i)
        modules.append(kit.finished(model,"Internal"+str(i),mat))
    anchors=layout.anchors

    highlight(selected)

func highlight(i:int):
    selected=posmod(i,NAMES.size())
    for k in modules.size():
        modules[k].material_override.set_shader_parameter("selected",k==selected)

func close():
    for o in saved:
        if is_instance_valid(o):
            o.material_override=saved[o][0]
            o.material_overlay=saved[o][1]
    saved.clear()
    for part in modules:
        if is_instance_valid(part):part.free()
    modules.clear()
    anchors.clear()
    focuses=false
