extends MeshInstance3D
## Shared artwork. Sources and mobile adaptations in fleet/rotors/CREDITS.txt.
const ART=preload("res://flight/enarxis.res")
const SHADE=preload("res://flight/enarxis.gdshader")
const SKIN=preload("res://flight/stores/coating.gdshader")
const Stores=preload("res://systems/air_stores.gd")
# Baked meshes and atlas indices. Group similar sub-variants under the
# same visual family. The selected catalogue key and handling never change.
const SAMPLES:=[301,2,102,202,401,503,605,701,901,1001,1602,1801,1901,2001,2101,2201,
                3407,3401,3402,3403,3406,1003,1004,1002,1401,1301,902,1701]
const SHAPES:=[
    ART,
    preload("res://flight/stores/01.res"),
    preload("res://flight/stores/02.res"),
    preload("res://flight/stores/03.res"),
    preload("res://flight/stores/04.res"),
    preload("res://flight/stores/05.res"),
    preload("res://flight/stores/06.res"),
    preload("res://flight/stores/07.res"),
    preload("res://flight/stores/08.res"),
    preload("res://flight/stores/09.res"),
    preload("res://flight/stores/10.res"),
    preload("res://flight/stores/11.res"),
    preload("res://flight/stores/12.res"),
    preload("res://flight/stores/13.res"),
    preload("res://flight/stores/14.res"),
    preload("res://flight/stores/15.res"),
    preload("res://flight/stores/16.res"),
    preload("res://flight/stores/17.res"),
    preload("res://flight/stores/18.res"),
    preload("res://flight/stores/19.res"),
    preload("res://flight/stores/20.res"),
    preload("res://flight/stores/21.res"),
    preload("res://flight/stores/22.res"),
    preload("res://flight/stores/23.res"),
    preload("res://flight/stores/24.res"),
    preload("res://flight/stores/25.res"),
    preload("res://flight/stores/26.res"),
    preload("res://flight/stores/27.res")]
# Body, wings, nose and markings, in sRGB. Avoid texture reads on every shot.
const SWATCHES:=[
    [], ["a5b1ac","586556","ebe1c9","b1412b"], ["949c89","475344","555d5b","e7a54a"],
    ["d6dad4","404c52","b5b3a5","cd8731"], ["dcded5","4d5960","292f36","e1ad45"],
    ["acbbc3","687988","e5dec9","e3ac37"], ["d1d1c5","727d80","edebdd","bd7227"],
    ["e5e3d1","969783","464a44","d67c32"], ["8c9a85","384939","c6c6bd","e6c068"],
    ["c0c3b9","717a7c","2d333b","cc6336"], ["c3c6b8","535c6a","d6c6a7","d59033"],
    ["8395a0","344955","536273","f0c579"], ["6d7f72","2c3b3c","393b36","e89340"],
    ["b0bba9","57666a","494d4b","ce6742"], ["a7aea6","59655d","e5d7b4","a4442b"],
    ["ced0bc","607061","ede6d7","c46942"], ["797f58","616548","dedac2","e0ac54"],
    ["465d45","788477","514e42","eeb449"], ["758568","485544","c9c7ab","da8831"],
    ["3a5339","5d705e","353e3d","e4bb5e"], ["8a969d","515d63","5b6052","d7a336"],
    ["475939","8b9467","cbad6d","e0c779"], ["919e95","535e62","353838","e9a953"],
    ["929277","5b6b5b","d1b571","ae6635"], ["bbc2b3","5c6e71","ecdbc0","b48136"],
    ["97a493","5c6861","898573","d17c44"], ["c1caca","545e64","6a7778","dbb253"],
    ["9dacae","444f60","d3d4c6","ce9735"]]
static var _paints:Dictionary={}

static func finish(key:int)->int:
    match key:
        0,301:return 0
        401:return 4
        805,901:return 8
        808,1001:return 9
        902:return 26
        1002:return 23
        1003:return 21
        1004:return 22
        3407:return 16
        3401:return 17
        3402:return 18
        3406:return 20
    match key/100:
        0:return 1
        1:return 2
        2:return 3
        5:return 5
        6,23:return 6
        7,8,11:return 7
        12,14:return 24
        13,15:return 25
        16:return 10
        17:return 27
        18:return 11
        19:return 12
        20:return 13
        21:return 14
        22:return 15
        34:return 19
    return 0

static func shape(key:int)->Mesh:
    return SHAPES[finish(key)]

static func enamel(key:=0)->ShaderMaterial:
    var i:=finish(key)
    if not _paints.has(i):
        var coat:=ShaderMaterial.new()
        coat.shader=SHADE if i==0 else SKIN
        if i!=0:
            var palette:Array=SWATCHES[i]
            coat.set_shader_parameter("hull",Color(palette[0]))
            coat.set_shader_parameter("flight",Color(palette[1]))
            coat.set_shader_parameter("nose",Color(palette[2]))
            coat.set_shader_parameter("band",Color(palette[3]))
            coat.set_shader_parameter("span",SHAPES[i].get_aabb().size.z)
        _paints[i]=coat
    return _paints[i]

var paint_key:=0

func select(key:int):
    paint_key=key
    mesh=shape(key)
    material_override=enamel(key)

func _ready():
    select(0)
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    visible=false

func show_at(p:Vector3,facing:Vector3,s:float):
    visible=true
    var up:=Vector3.UP if absf(facing.normalized().y)<.99 else Vector3.RIGHT
    transform=Transform3D(Basis.looking_at(facing,up).scaled(Vector3.ONE*s),p)
