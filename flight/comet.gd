extends MeshInstance3D
## Shared arcade artwork. ENARXIS by projecthermesuop, CC BY 4.0.
## Source, credit and visual edits are listed in fleet/rotors/CREDITS.txt.
const ART=preload("res://flight/enarxis.res")
const SHADE=preload("res://flight/enarxis.gdshader")
static var paint:ShaderMaterial
static func enamel()->ShaderMaterial:
    if not paint:
        paint=ShaderMaterial.new()
        paint.shader=SHADE
    return paint

func _ready():
    mesh=ART
    material_override=enamel()
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    visible=false

func show_at(p:Vector3,facing:Vector3,s:float):
    visible=true
    var up:=Vector3.UP if absf(facing.normalized().y)<.99 else Vector3.RIGHT
    transform=Transform3D(Basis.looking_at(facing,up).scaled(Vector3.ONE*s),p)
