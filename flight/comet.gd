extends MeshInstance3D
## Shared arcade artwork. ENARXIS by projecthermesuop, CC BY 4.0.
## Source, credit and visual edits are listed in fleet/rotors/CREDITS.txt.
const ART=preload("res://flight/enarxis.res")
const SHADE=preload("res://flight/enarxis.gdshader")
const Stores=preload("res://systems/air_stores.gd")
# Restrict variants to the same mesh and eight shared finishes. The rear
# socket stays at the same local offset even on the short helicopter art.
const SAMPLES:=[301,2,503,401,1901,2101,3407,3402]
const COLOURS:=[Color("cc963e"),Color("e9dbc1"),Color("d4ae62"),Color("94a6ac"),Color("ebcc82"),Color("e19854"),Color("d6ba7c"),Color("d68d52")]
const CUTS:=[
    Vector4(1.,1.,1.,0.),Vector4(1.075,1.08,1.04,1.),
    Vector4(1.05,1.13,.77,2.),Vector4(.97,.92,.88,1.),
    Vector4(.93,.97,.95,2.),Vector4(.87,1.2,1.18,0.),
    Vector4(.75,.82,.6,1.),Vector4(.88,1.26,.75,2.)]
static var _paints:Dictionary={}

static func finish(key:int)->int:
    if key==0:return 0
    if key==401:return 3
    if key/100 in [18,19,20]:return 4
    match Stores.mode(key):
        Stores.SEMI:return 1
        Stores.ACTIVE:return 2
        Stores.MANUAL,Stores.BEAM:return 5
        Stores.SALVO:return 6 if key in [3401,3407] else 7
    return 0

static func enamel(key:=0)->ShaderMaterial:
    var i:=finish(key)
    if not _paints.has(i):
        var coat:=ShaderMaterial.new()
        coat.shader=SHADE
        coat.set_shader_parameter("marking",COLOURS[i])
        coat.set_shader_parameter("cut",CUTS[i])
        _paints[i]=coat
    return _paints[i]

func _ready():
    mesh=ART
    material_override=enamel()
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    visible=false

func show_at(p:Vector3,facing:Vector3,s:float):
    visible=true
    var up:=Vector3.UP if absf(facing.normalized().y)<.99 else Vector3.RIGHT
    transform=Transform3D(Basis.looking_at(facing,up).scaled(Vector3.ONE*s),p)
