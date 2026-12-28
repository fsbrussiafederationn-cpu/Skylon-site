extends MeshInstance3D
## One unlit mesh for the whole team. A translucent centre and zero-alpha
## sides feather the ribbons in both the cockpits and the replay viewer.
const PALETTE:=[Color("f7f5ea"),Color("dc4e37"),Color("4a92ef"),Color("ebbe42"),Color("60c6ac"),Color("dc8ec3")]
var trace:=ImmediateMesh.new()

func _init():
    name="TeamSmoke"
    mesh=trace
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    var m:=StandardMaterial3D.new()
    m.vertex_color_use_as_albedo=true
    m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    m.cull_mode=BaseMaterial3D.CULL_DISABLED
    material_override=m

func paint(tails:Array,palette:Array,eye:Vector3):
    trace.clear_surfaces()
    var emitted:=false
    for i in mini(tails.size(),palette.size()):
        var path:PackedVector3Array=tails[i]
        if path.size()<2:continue
        if not emitted:
            trace.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
            emitted=true
        var tint:Color=PALETTE[clampi(int(palette[i]),0,PALETTE.size()-1)]
        var edge:=Color(tint,0.)
        var previous:=Vector3.ZERO
        var previous_color:=edge
        for j in path.size():
            var center:=path[j]
            var direction:=path[mini(path.size()-1,j+1)]-path[maxi(0,j-1)]
            var side:=direction.cross(eye-center).normalized()
            if side.dot(previous)<0.:side=-side
            var age:=float(path.size()-j-1)/38.
            var spread:=side*(1.15+8.9*age)
            var color:=Color(tint,.79*(1.-age)*(1.-age))
            if j>0:
                var a:=path[j-1]
                var strip:=[a-previous,a,a+previous,center-spread,center,center+spread]
                for k in [0,1,4,0,4,3,1,2,5,1,5,4]:
                    trace.surface_set_color(previous_color if k==1 else color if k==4 else edge)
                    trace.surface_add_vertex(strip[k])
            previous=spread
            previous_color=color
    if emitted:trace.surface_end()
