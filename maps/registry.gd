extends RefCounted
## METRES. These two 36/18 strips share the same clear approach in every region.
const EXTRA := [Vector2(-4080,540),Vector2(8220,9060)]
const NAMES := ["Альпы","Арктика","Пустыня","Острова","Мегаполис"]
const FIELDS := [["Ледник","Медовая"],["Полюс","Новая Земля"],["Уступ","Мираж"],["Лагуна","Сантора"],["Запад","Залив"]]

static func relief(stream:FileAccess, mipmaps:bool=true)->Texture2D:
    var image:=Image.new()
    var bytes:=stream.get_32()
    if bytes==0 or bytes>stream.get_length()-stream.get_position():return null
    if image.load_jpg_from_buffer(stream.get_buffer(bytes))!=OK:return null
    if mipmaps:image.generate_mipmaps()
    return ImageTexture.create_from_image(image)

# The terrain, moving map and route editor share a single texture per
# active region. Leaving the region releases it without a persistent cache.
static var _charts:Dictionary={}
static func card(id:int)->Texture2D:
    if id<0 or id>=NAMES.size():id=0
    if _charts.has(id):
        var previous:Texture2D=_charts[id].get_ref()
        if previous:return previous
    var path:="res://terrain/district%d.bin"%id
    if FileAccess.file_exists(path):
        var atlas:=relief(FileAccess.open(path,FileAccess.READ))
        if atlas:_charts[id]=weakref(atlas)
        return atlas
    if id==0:return load("res://flight/chart.res")
    var stream:=FileAccess.open("res://terrain/zone%d.bin"%id,FileAccess.READ)
    if stream==null:return null
    return relief(stream)

# Original surveys centred at the origin remain at their original coordinates.
const HALF := 30000.
const WIDTH := 2.*HALF
# Clockwise: civic centre, collapsed citadel, hill station, old viaduct.
const SITES := [
    Vector2(21480,-18600), Vector2(-23280,21240),
    Vector2(-21720,-23160), Vector2(24600,20880)]
const LEVEL := [
    [335.,828.,1135.,555.],[42.,290.,474.,87.],[58.,186.,96.,144.],
    [16.,65.,115.,38.],[36.,152.,219.,61.]]
const LABELS := [
    ["Эдельштадт","Руины Монфер","Приют Гребень","Старый виадук"],
    ["Северград","Полярные руины","Станция Иней","Ледяной мост"],
    ["Аль-Нур","Руины цитадели","Караван-сарай","Акведук"],
    ["Порто-Соль","Руины маяка","Остров Ветра","Акведук Санта"],
    ["Новый город","Руины форта","Старая обсерватория","Виадук Восток"]]

static func site(id:int,slot:int)->Vector2:
    var p:Vector2=SITES[slot]
    for i in id%4:p=Vector2(-p.y,p.x)
    return p
