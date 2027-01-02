extends MeshInstance3D
## Single transient triangle surface, shared by live effects and the replay viewer.
var _drawing:=false
var painter := ImmediateMesh.new()
var paint := ShaderMaterial.new()

func _ready():
    mesh=painter
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    paint.shader=preload("res://flight/ember.gdshader")

func clear():
    if painter.get_surface_count():painter.clear_surfaces()

func finish():
    if _drawing:
        painter.surface_end()
        _drawing=false

func line(a:Vector3,b:Vector3,right:Vector3,color:Color,kind:=0.):
    if not _drawing:
        painter.surface_begin(Mesh.PRIMITIVE_TRIANGLES,paint)
        _drawing=true
    painter.surface_set_color(color)
    painter.surface_set_uv(Vector2(kind,0))
    painter.surface_add_vertex(a-right)
    painter.surface_set_uv(Vector2(kind,1))
    painter.surface_add_vertex(a+right)
    painter.surface_set_uv(Vector2(kind+1.,1))
    painter.surface_add_vertex(b+right)
    painter.surface_add_vertex(b+right)
    painter.surface_set_uv(Vector2(kind+1.,0))
    painter.surface_add_vertex(b-right)
    painter.surface_set_uv(Vector2(kind,0))
    painter.surface_add_vertex(a-right)

func star(a:Vector3,rad:float,c:Color,eye:Basis):
    var x:=eye.x*rad*1.63
    line(a-x,a+x,eye.y*rad*1.63,c,2.)
