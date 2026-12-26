extends Node3D
## Три вымышленные машины. Начало координат на уровне колёс, перед по -Z.
## Кузов и весь декор собраны в один меш. Колёса вращаются через MultiMesh.
const TIRE := Color("222629")
const BLACK := Color("131a1c")
const STEEL := Color("434b48")
const GRAY := Color("79817b")
const RED := Color("fc3b27")
const GLASS := Color("213442")
const GLOW := Color("ffe6aa")
const ORANGE := Color("ff932d")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
var bounds := Vector3.ZERO
var _body := MeshInstance3D.new()
var _tires := MultiMeshInstance3D.new()
var _shadow := MeshInstance3D.new()
var _rim := Color("636947")
var _radius := .59
var _axles := PackedVector3Array()
var _points := PackedVector3Array()
var _colors := PackedColorArray()
var _wreck := false

# Клубы пыли движутся по пройденному пути. При паузе след замирает.
const DUST_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D patina : repeat_enable, filter_linear_mipmap;
uniform float run;
uniform float amount;
uniform float rear;
uniform float track;
varying float fade;
varying vec2 bias;
void vertex() {
 float t=fract(run*.13+COLOR.r);
 float sign_x=COLOR.g*2.-1.;
 float k=COLOR.b;
 float s=t*(.65+amount*.35);
 vec3 center=vec3(sign_x*(track+s*(.48+k)),.22+s*(.54+k*.68),rear+.16+s*(2.5+4.1*amount));
 vec4 c=MODELVIEW_MATRIX*vec4(center,1.);
 c.xy+=(UV-.5)*vec2(1.08,.88)*(.54+s*2.35);
 POSITION=PROJECTION_MATRIX*c;
 fade=(1.-smoothstep(.25,1.,t))*smoothstep(0.,.20,t)*amount;
 bias=vec2(k*1.47,t*.28);
}
void fragment(){
 vec2 uv=UV*2.-1.;
 float grain=texture(patina,UV*.76+bias).r;
 float m=1.-dot(uv,uv)+(grain-.5)*.72;
 ALPHA=smoothstep(.04,.98,m)*fade*.32;
 ALBEDO=mix(vec3(.51,.428,.306),vec3(.91,.837,.715),grain);
}
"""
const FINISH=preload("res://vehicle_finish.gdshader")
static var _texture:Texture2D
static var _dust_shader:Shader
var _normals:=PackedVector3Array()
var _uvs:=PackedVector2Array()
var _dust:=MeshInstance3D.new()
var _wake:=ShaderMaterial.new()
var _drive:=0.
var _dust_amount:=0.

func set_dust(amount:float) -> void:
    amount=0. if _wreck else clampf(amount,0.,1.)
    _dust.visible=amount>.01
    if not is_equal_approx(_dust_amount,amount):
        _dust_amount=amount
        _wake.set_shader_parameter("amount",amount)
        _wake.set_shader_parameter("run",_drive)

func _make_dust() -> void:
    var mesh:=ArrayMesh.new()
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    var points:=PackedVector3Array()
    var colors:=PackedColorArray()
    var uv:=PackedVector2Array()
    for i in 12:
        var col:=Color(float(i)/12.,i%2,fposmod(.417*i,1.0))
        for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
            points.append(Vector3(corner.x,corner.y,0))
            uv.append(corner)
            colors.append(col)
    arrays[Mesh.ARRAY_VERTEX]=points
    arrays[Mesh.ARRAY_COLOR]=colors
    arrays[Mesh.ARRAY_TEX_UV]=uv
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    if not _dust_shader:
        _dust_shader=Shader.new()
        _dust_shader.code=DUST_CODE
    _wake.shader=_dust_shader
    _wake.set_shader_parameter("patina",_texture)
    _wake.set_shader_parameter("rear",bounds.z*.46)
    _wake.set_shader_parameter("track",bounds.x*.38)
    _dust.mesh=mesh
    _dust.material_override=_wake
    _dust.custom_aabb=AABB(Vector3(-4.,-.6,1.),Vector3(8.,4.5,12.))
    _dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    set_dust(0.)

func _reset_mesh() -> void:
    _points.clear()
    _colors.clear()
    _normals.clear()
    _uvs.clear()

func _material_id(c:Color) -> float:
    if c==GLASS:return .76
    if c==GLOW or c==RED or c==ORANGE:return .95
    if c==TIRE or c==BLACK or c==Color("303131"):return .38
    if c==GRAY or c==STEEL:return .56
    if c==Color("989664") or c==Color("86845b") or c==Color("6c704c"):return .21
    return .06

func setup(kind:int) -> void:
    if _body.get_parent()==null:
        add_child(_body)
        add_child(_tires)
        add_child(_shadow)
        add_child(_dust)
    if not _texture:
        var noise:=FastNoiseLite.new()
        noise.seed=43212
        noise.frequency=.051
        noise.fractal_octaves=5
        var image:=noise.get_seamless_image(192,192)
        image.generate_mipmaps()
        _texture=ImageTexture.create_from_image(image)
    _wreck=false
    _axles.clear()
    _reset_mesh()
    match kind:
        1: _patrol()
        2: _carrier()
        _: _transport()
    _details(kind)
    _body.mesh=_batch()
    _reset_mesh()
    _wheel(Vector3.ZERO,.38 if kind==2 else .46,_radius,Basis.IDENTITY,kind==2)
    var mm:=MultiMesh.new()
    mm.transform_format=MultiMesh.TRANSFORM_3D
    mm.mesh=_batch()
    mm.instance_count=_axles.size()
    _tires.multimesh=mm
    animate(0.)
    _reset_mesh()
    _contact()
    _shadow.mesh=_batch(true)
    _make_dust()
    _shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _reset_mesh()

func animate(distance:float) -> void:
    if _wreck or _tires.multimesh==null: return
    _drive=fposmod(distance,1000.)
    if _dust.visible:_wake.set_shader_parameter("run",_drive)
    var turn:=Basis(X,-distance/_radius)
    for i in _axles.size():
        _tires.multimesh.set_instance_transform(i,Transform3D(turn,_axles[i]))

func destroy() -> void:
    if _wreck or not _body.mesh: return
    _wreck=true
    set_dust(0.)
    var arr:=_body.mesh.surface_get_arrays(0)
    _points=arr[Mesh.ARRAY_VERTEX]
    _colors=arr[Mesh.ARRAY_COLOR]
    _uvs=arr[Mesh.ARRAY_TEX_UV]
    _normals=arr[Mesh.ARRAY_NORMAL]
    # Смятый верх, покоробленные створки и следы копоти. Соседние грани
    # в общих вершинах деформируются одинаково.
    for i in _points.size():
        var p:=_points[i]
        var f:=smoothstep(.85,bounds.y,p.y)
        var k:=sin(2.4*p.z+p.x)
        var scorch:=sin(7.5*p.x-3.1*p.z+2.6*p.y)
        _points[i]=p+Vector3(.34*k-.17,p.y*(-.31+.114*k)+.20*scorch,.20*scorch)*f
        var burnt:=Color("171717").lerp(Color("4a3830"),.45+.23*k+.27*scorch)
        _colors[i]=burnt.lerp(_colors[i],.14*(1.-f))
    for side in [-1,1]:
        var start:=Vector3(.39*side,bounds.y*.48,.6*side)
        _beam(start,start+Vector3(.8*side,bounds.y*.33,.56),.078,STEEL)
        _box(Vector3(side*bounds.x*.61,.135,bounds.z*.22),Vector3(.73,.09,.91),Color("473b32"),Basis(Y,.6)*Basis(X,.18))
    _body.mesh=_batch()
    _reset_mesh()
    for i in _axles.size():
        var p:=_axles[i]
        var tilt:=.61 if i==0 or i==_axles.size()-1 else .08
        _tires.multimesh.set_instance_transform(i,Transform3D(Basis(Z,tilt*signf(p.x)),p+Vector3(signf(p.x)*tilt*.35,-.1,0)))

func _batch(shadow:=false) -> ArrayMesh:
    var mesh:=ArrayMesh.new()
    var arrays:=[]
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX]=_points
    arrays[Mesh.ARRAY_COLOR]=_colors
    if not shadow:
        arrays[Mesh.ARRAY_NORMAL]=_normals
        arrays[Mesh.ARRAY_TEX_UV]=_uvs
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
    if not shadow:
        var mat3d:=ShaderMaterial.new()
        mat3d.shader=FINISH
        mat3d.set_shader_parameter("patina",_texture)
        mat3d.set_shader_parameter("wreck",_wreck)
        mesh.surface_set_material(0,mat3d)
        return mesh
    var mat:=StandardMaterial3D.new()
    mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.vertex_color_use_as_albedo=true
    mat.vertex_color_is_srgb=true
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    if shadow: mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
    mesh.surface_set_material(0,mat)
    return mesh

func _contact() -> void:
    var shade:=Color(.03,.04,.05,.68)
    var clear:=Color(shade,0.)
    var c:=Vector3(.06,.018,-.09)
    var w:=bounds.x*.51
    var d:=bounds.z*.48
    for i in 4:
        var a:=c+Vector3([-w,w,w,-w][i],0,[-d,-d,d,d][i])
        var b:=c+Vector3([w,w,-w,-w][i],0,[-d,d,d,-d][i])
        var edge:=Vector3(1.+.64/w,1.,1.+.67/d)
        var u:=a*edge
        var v:=b*edge
        _points.append_array([c,a,b,a,b,u,u,b,v])
        _colors.append_array([shade,shade,shade,shade,shade,clear,clear,shade,clear])

    for p in _axles:
        var hub:=Vector3(p.x,.029,p.z)
        var umbra:=Color(.03,.025,.02,.56)
        for i in 12:
            var u:=Vector3(.56*cos(i*TAU/12),0,.74*sin(i*TAU/12))
            var v:=Vector3(.56*cos((i+1)*TAU/12),0,.74*sin((i+1)*TAU/12))
            _points.append_array([hub,hub+u,hub+v])
            _colors.append_array([umbra,clear,clear])

func _face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color) -> void:
    var n:=(b-a).cross(c-a).normalized()
    var color:=Color(col,_material_id(col))
    _normals.append_array([n,n,n,n,n,n])
    _uvs.append_array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN])
    _points.append_array([a,b,c,a,c,d])
    _colors.append_array([color,color,color,color,color,color])

func _box(p:Vector3,size:Vector3,col:Color,b:=Basis.IDENTITY) -> void:
    var right:=b.x*size.x*.5
    var up:=b.y*size.y*.5
    var back:=b.z*size.z*.5
    for side in [-1,1]:
        var m:Vector3=p+right*side
        var v:Vector3=up*side
        _face(m-v-back,m+v-back,m+v+back,m-v+back,col)
        m=p+up*side
        v=back*side
        _face(m-v-right,m+v-right,m+v+right,m-v+right,col)
        m=p+back*side
        v=right*side
        _face(m-v-up,m+v-up,m+v+up,m-v+up,col)

func _hull(y:float,w:float,z0:float,z1:float,h:float,top:float,front:float,back:float,col:Color) -> void:
    # Усечённый корпус с независимым наклоном всех четырёх бортов.
    var lo:=[Vector3(-w/2,y,z0),Vector3(w/2,y,z0),Vector3(w/2,y,z1),Vector3(-w/2,y,z1)]
    var hi:=[Vector3(-top/2,y+h,front),Vector3(top/2,y+h,front),Vector3(top/2,y+h,back),Vector3(-top/2,y+h,back)]
    for i in 4: _face(lo[i-1],hi[i-1],hi[i],lo[i],col)
    _face(lo[0],lo[1],lo[2],lo[3],col)
    _face(hi[3],hi[2],hi[1],hi[0],col)

func _beam(a:Vector3,b:Vector3,size:float,c:Color) -> void:
    var d:=(b-a).normalized()
    var n:=X if absf(d.x)<.95 else Z
    var side:=d.cross(n).normalized()
    _box((a+b)*.5,Vector3(size,size,a.distance_to(b)),c,Basis(side,d.cross(side),d))

func _drum(p:Vector3,axis:Vector3,r:float,h:float,c:Color,sides:=12) -> void:
    var u:=Y if absf(axis.y)<.95 else Z
    var v:=axis.cross(u)
    var f:=p+axis*h*.5
    var g:=p-axis*h*.5
    for i in sides:
        var a:=TAU*i/sides
        var b:=TAU*(i+1)/sides
        var q:=(u*cos(a)+v*sin(a))*r
        var s:=(u*cos(b)+v*sin(b))*r
        _face(g+q,g+s,f+s,f+q,c)
        _points.append_array([f,f+q,f+s,g,g+s,g+q])
        _normals.append_array([axis,axis,axis,-axis,-axis,-axis])
        var center:=Vector2(.5,.5)
        var xy:=center+.5*Vector2(cos(a),sin(a))
        var yz:=center+.5*Vector2(cos(b),sin(b))
        _uvs.append_array([center,xy,yz,center,yz,xy])
        var a1:=Color(c,_material_id(c))
        var a2:=a1
        _colors.append_array([a1,a1,a1,a2,a2,a2])

func _wheel(p:Vector3,width:float,r:float,ax:Basis,track:=false) -> void:
    _drum(p,ax.x,r*.94,width,TIRE,16)
    _drum(p,ax.x,r*.68,width+.016,BLACK,16)
    _drum(p,ax.x,r*.56,width+.034,_rim,12)
    _drum(p,ax.x,r*.36,width+.053,STEEL,10)
    _drum(p,ax.x,r*.20,width+.077,_rim,8)
    if not track:
        for i in 16:
            var rot:=ax*Basis(X,TAU*i/16.)
            _box(p+rot.y*(r*.94),Vector3(width+.018,r*.116,r*.265),Color("303131"),rot)
    for i in 6:
        var spoke:=ax*Basis(X,TAU*i/6.)
        _drum(p+spoke.y*r*.43,ax.x,r*.053,width+.064,GRAY,5)

func _chevron(x:float,y:float,z:float,r:float) -> void:
    for s in [-1,1]:
        _beam(Vector3(x,y-r*.41,z),Vector3(x+s*r,y+r*.48,z),r*.29,ORANGE)

func _rear_lamps(w:float,y:float,z:float) -> void:
    for s in [-1,1]:
        _box(Vector3(s*w,y,z),Vector3(.48,.235,.08),BLACK)
        _box(Vector3(s*w,y,z+.05),Vector3(.229,.15,.035),RED)
        _box(Vector3(s*(w+.164),y,z+.05),Vector3(.07,.15,.035),ORANGE)

func _transport() -> void:
    bounds=Vector3(2.64,3.45,7.76)
    _radius=.596
    _rim=Color("65704a")
    var paint:=Color("788056")
    var canvas:=Color("989664")
    var seam:=Color("6c704c")
    _box(Vector3(0,.82,0),Vector3(1.47,.60,7.5),BLACK)
    _box(Vector3(0,1.19,1.08),Vector3(2.54,.21,5.06),_rim)
    _box(Vector3(0,.84,-3.69),Vector3(2.62,.35,.37),STEEL)
    _box(Vector3(0,1.53,-2.62),Vector3(2.39,.86,2.14),paint)
    _hull(1.96,2.39,-3.69,-1.55,1.00,2.26,-3.36,-1.55,paint)
    _box(Vector3(0,2.99,-2.46),Vector3(2.36,.1,1.94),_rim)
    _box(Vector3(0,3.06,-2.31),Vector3(1.28,.075,.99),paint)
    _box(Vector3(0,1.55,-3.707),Vector3(1.52,.68,.07),BLACK)
    for i in 6:
        _box(Vector3(0,1.285+i*.10,-3.75),Vector3(1.43,.037,.04),STEEL)
    for s in [-1,1]:
        for z in [-2.64,1.52,2.91]:
            _axles.append(Vector3(s*1.03,_radius,z))
        _box(Vector3(s*.577,2.463,-3.54),Vector3(1.06,.87,.05),GLASS,Basis(X,.319))
        _box(Vector3(s*.96,1.32,-3.715),Vector3(.295,.22,.076),GLOW)
        _box(Vector3(s*1.17,2.47,-2.66),Vector3(.048,.76,1.28),GLASS,Basis(Z,s*.062))
        _box(Vector3(s*1.21,1.69,-2.22),Vector3(.056,.067,.31),BLACK)
        _box(Vector3(s*1.29,1.26,-2.64),Vector3(.14,.13,1.55),_rim)
        _box(Vector3(s*1.27,2.40,-3.27),Vector3(.36,.044,.08),STEEL)
        _box(Vector3(s*1.44,2.43,-3.27),Vector3(.18,.37,.09),BLACK)
        _box(Vector3(s*1.02,.873,-.65),Vector3(.45,.55,1.42),_rim)
        for z in [-1.17,-.28]:
            _box(Vector3(s*1.25,.875,z),Vector3(.04,.55,.09),STEEL)
        for z in [-2.02,3.5]:
            _box(Vector3(s*1.03,.718,z),Vector3(.51,.91,.08),BLACK)
    # Каркас и поперечные рёбра тента.
    _box(Vector3(0,1.64,1.09),Vector3(2.51,.71,4.84),paint)
    _hull(1.98,2.5,-1.31,3.49,1.02,2.47,-1.30,3.48,canvas)
    _hull(3.,2.47,-1.30,3.48,.37,1.73,-1.30,3.48,canvas)
    for i in 6:
        var z:= -1.30+.954*i
        _box(Vector3(0,3.394,z),Vector3(1.79,.05,.089),seam)
        for s in [-1,1]:
            _beam(Vector3(s*.869,3.39,z),Vector3(s*1.254,3.,z),.074,seam)
            _box(Vector3(s*1.254,2.48,z),Vector3(.048,1.06,.09),seam)
            _box(Vector3(s*1.278,1.65,z),Vector3(.07,.71,.13),_rim)
            _box(Vector3(s*1.277,1.968,z),Vector3(.092,.24,.085),STEEL)
    for s in [-1,1]:
        _box(Vector3(s*1.26,2.,1.09),Vector3(.08,.084,4.84),seam)
        _box(Vector3(s*1.276,1.634,1.09),Vector3(.044,.045,4.84),_rim)
        _box(Vector3(s*1.12,2.40,3.50),Vector3(.054,1.65,.054),_rim)
        _box(Vector3(s*.848,1.71,3.53),Vector3(.065,.64,.078),STEEL)
    _box(Vector3(0,.839,3.708),Vector3(2.45,.31,.23),STEEL)
    _box(Vector3(0,2.62,3.506),Vector3(2.12,1.16,.038),seam)
    _box(Vector3(0,2.61,3.53),Vector3(2.02,1.09,.033),Color("86845b"))
    _wheel(Vector3(-.46,2.15,3.687),.319,.583,Basis(Y,PI/2))
    _chevron(.543,2.49,3.56,.418)
    _rear_lamps(.96,1.17,3.604)

func _patrol() -> void:
    bounds=Vector3(2.47,2.52,5.66)
    _radius=.573
    var paint:=Color("c4a774")
    _rim=Color("90815c")
    var trim:=Color("a58b5e")
    _box(Vector3(0,.72,0),Vector3(1.47,.62,5.05),BLACK)
    _hull(.84,1.86,-2.62,2.435,.63,2.24,-2.59,2.435,paint)
    _hull(1.47,2.18,-2.59,-1.23,.174,1.98,-2.35,-1.25,trim)
    _hull(1.47,2.24,-1.32,2.43,.79,1.91,-.76,2.21,paint)
    _box(Vector3(0,2.279,.745),Vector3(1.97,.11,3.04),trim)
    _box(Vector3(0,1.22,-2.643),Vector3(1.43,.43,.09),BLACK)
    _box(Vector3(0,.89,-2.692),Vector3(2.33,.27,.25),STEEL)
    _box(Vector3(0,.82,2.52),Vector3(2.39,.254,.252),STEEL)
    for i in 9:
        _box(Vector3(-.62+i*.155,1.22,-2.704),Vector3(.059,.4,.04),trim)
    for i in 4:
        _box(Vector3(0,1.65,-2.12+.135*i),Vector3(.91,.03,.075),_rim)
    _drum(Vector3(0,2.398,.12),Y,.615,.134,_rim)
    _drum(Vector3(0,2.474,.12),Y,.50,.042,paint)
    _beam(Vector3(-.14,2.51,.44),Vector3(.14,2.51,.44),.05,STEEL)
    for s in [-1,1]:
        _box(Vector3(s*.854,1.301,-2.614),Vector3(.31,.185,.05),GLOW)
        _box(Vector3(s*.482,1.92,-1.034),Vector3(.905,.65,.063),GLASS,Basis(X,.617))
        _box(Vector3(s*1.173,1.76,-.8),Vector3(.36,.055,.05),STEEL)
        _box(Vector3(s*1.31,1.817,-.8),Vector3(.201,.261,.1),BLACK)
        _box(Vector3(s*1.116,.681,0),Vector3(.18,.12,2.23),STEEL)
        _box(Vector3(s*.89,2.397,.96),Vector3(.06,.099,2.15),STEEL)
        for z in [-1.787,1.729]:
            _axles.append(Vector3(s*.98,_radius,z))
            _box(Vector3(s*1.083,1.238,z),Vector3(.332,.164,.955),_rim)
            for k in [-1,1]:
                _box(Vector3(s*1.083,1.023,z+k*.567),Vector3(.332,.424,.163),_rim,Basis(X,-k*.56))
        for z in [-.364,.663,1.703]:
            _box(Vector3(s*1.036,1.893,z),Vector3(.063,.474,.795),GLASS,Basis(Z,.208*s))
            _box(Vector3(s*1.121,1.425,z+.255),Vector3(.055,.058,.222),STEEL)
            _box(Vector3(s*1.055,1.162,z+.478),Vector3(.041,.6,.039),_rim,Basis(Z,-s*.275))
        _box(Vector3(s*.47,1.896,2.34),Vector3(.805,.431,.073),GLASS,Basis(X,-.268))
    for j in 3:
        _box(Vector3(0,2.398,1.252+.31*j),Vector3(1.83,.07,.08),STEEL)
    _wheel(Vector3(-.257,1.442,2.621),.33,.543,Basis(Y,PI/2))
    _chevron(.652,1.33,2.477,.301)
    _rear_lamps(.91,1.002,2.491)

func _carrier() -> void:
    bounds=Vector3(3.04,2.38,6.40)
    _radius=.38
    _rim=Color("56634c")
    var paint:=Color("748565")
    var sand:=Color("87815d")
    _hull(.325,1.83,-2.809,2.706,1.026,2.87,-3.16,3.109,_rim)
    _hull(1.316,2.92,-3.16,3.119,.621,2.31,-1.799,2.901,paint)
    _box(Vector3(0,1.973,.502),Vector3(2.35,.087,4.812),_rim)
    _box(Vector3(0,1.204,3.057),Vector3(1.489,1.456,.121),STEEL)
    _box(Vector3(0,1.215,3.124),Vector3(1.301,1.346,.057),paint)
    _chevron(0,1.39,3.177,.43)
    _rear_lamps(1.1,1.237,3.121)
    for s in [-1,1]:
        var x:float=s*1.219
        for j in 7:
            _axles.append(Vector3(x,.418,-2.19+.735*j))
        _box(Vector3(x,.652,0),Vector3(.466,.612,5.084),BLACK)
        _box(Vector3(x,.06,0),Vector3(.566,.104,4.85),TIRE)
        _box(Vector3(x,1.022,0),Vector3(.588,.201,6.001),TIRE)
        for j in 17:
            _box(Vector3(x,.058,-2.274+.284*j),Vector3(.602,.116,.18),STEEL)
        for k in [-1,1]:
            _box(Vector3(x,.564,2.697*k),Vector3(.562,1.238,.131),TIRE,Basis(X,.571*k))
            for j in 5:
                _box(Vector3(x,.149+.211*j,k*(2.451+.135*j)),Vector3(.596,.108,.174),STEEL,Basis(X,.571*k))
        _box(Vector3(x,1.151,0),Vector3(.605,.142,6.283),_rim)
        for j in 7:
            var z:float=-2.584+.852*j
            _box(Vector3(s*1.47,1.028,z),Vector3(.124,.508,.823),[paint,_rim,sand,paint,STEEL,paint,_rim][j])
            _box(Vector3(s*1.536,1.139,z),Vector3(.026,.092,.13),STEEL)
        for j in 3:
            _box(Vector3(s*1.301,1.688,-.627+j*1.205),Vector3(.17,.335,1.108),[_rim,sand,paint][j],Basis(Z,.452*s))
            _box(Vector3(s*1.413,1.651,-.627+j*1.205),Vector3(.053,.108,.318),BLACK,Basis(Z,.452*s))
        _box(Vector3(s*1.19,1.313,-3.157),Vector3(.238,.124,.082),GLOW)
        _box(Vector3(s*.693,2.125,2.035),Vector3(.617,.24,1.108),sand)
        for z in [1.73,2.306]:
            _box(Vector3(s*.693,2.133,z),Vector3(.634,.242,.085),STEEL)
        _drum(Vector3(s*.837,2.055,-1.37),Y,.28,.085,paint)
        _box(Vector3(s*.837,2.128,-1.494),Vector3(.258,.116,.16),BLACK)
        for j in 6:
            _box(Vector3(s*.853,2.024,-.045+.15*j),Vector3(.501,.02,.093),STEEL)
    _drum(Vector3(0,2.143,-.532),Y,.848,.252,paint,8)
    _drum(Vector3(0,2.283,-.532),Y,.526,.075,STEEL,12)
    _drum(Vector3(0,2.351,-.532),Y,.419,.068,_rim,12)
    _box(Vector3(0,2.363,-.968),Vector3(.543,.117,.154),GLASS)
    _beam(Vector3(-.709,1.504,-2.788),Vector3(.709,1.504,-2.788),.104,_rim)

func _details(kind:int) -> void:
    # Кожухи мостов и тяжёлые поперечины под днищем.
    for p in _axles:
        if p.x<0.:continue
        _drum(Vector3(0,p.y,p.z),X,_radius*.19,p.x*2.,BLACK,8)
        if kind!=2:
            _box(Vector3(0,p.y,p.z),Vector3(.48,.31,.36),STEEL)
    # Защитные скобы и буксировочные проушины.
    var back:float=[3.78,2.60,3.10][kind]
    var bumper:float=[.846,.818,.85][kind]
    for s in [-1,1]:
        var x:float=s*bounds.x*.26
        _box(Vector3(x,bumper,back+.04),Vector3(.18,.16,.08),BLACK)
        _box(Vector3(x,bumper,back+.086),Vector3(.11,.065,.037),GRAY)
        _box(Vector3(x,bumper-.081,back+.091),Vector3(.19,.035,.041),STEEL)
    match kind:
        0:_tent()
        1:_rack()
        2:_grilles()

func _tent():
    var strap:=Color("484937")
    var thread:=Color("b1ab7d")
    # Фиксаторы, пряжки и провисшие между стойками шнуры.
    for i in 5:
        var z:= -1.30+.954*i
        for sign_x in [-1.,1.]:
            var x:float=1.301*sign_x
            _beam(Vector3(x,2.008,z),Vector3(x,1.77,z+.475),.021,strap)
            _beam(Vector3(x,1.77,z+.475),Vector3(x,2.008,z+.954),.021,strap)
            _box(Vector3(x,1.747,z+.475),Vector3(.049,.091,.136),STEEL)
            _box(Vector3(x,1.973,z),Vector3(.066,.095,.102),GRAY)
            _box(Vector3(x,1.411,z),Vector3(.06,.099,.156),BLACK)
            _box(Vector3(x*.963,2.065,z+.48),Vector3(.022,.098,.81),Color("6c704c"))
    for s in [-1.,1.]:
        var x:float=s*.97
        _box(Vector3(x,2.52,3.56),Vector3(.056,1.348,.046),strap)
        for y in [2.148,2.94]:
            _box(Vector3(x,y,3.59),Vector3(.114,.1,.041),GRAY)
            _box(Vector3(x,y,3.616),Vector3(.065,.045,.02),BLACK)
        _box(Vector3(s*1.12,3.064,-2.445),Vector3(.033,.039,1.83),STEEL)
        _box(Vector3(s*.888,3.099,-3.39),Vector3(.184,.088,.078),ORANGE)
        _beam(Vector3(s*.89,2.11,-3.698),Vector3(s*.23,2.261,-3.649),.033,BLACK)
        _box(Vector3(s*1.221,1.564,-2.627),Vector3(.032,.026,1.48),_rim)
        _box(Vector3(s*1.08,1.442,3.533),Vector3(.257,.143,.087),ORANGE)
        _box(Vector3(s*1.02,1.489,-3.723),Vector3(.386,.046,.069),STEEL)
    _box(Vector3(0.,3.055,3.532),Vector3(2.162,.09,.067),strap)
    _drum(Vector3(0.,3.127,3.551),X,.086,1.952,thread,12)
    for x in [-.82,-.26,.26,.82]:
        _drum(Vector3(x,3.127,3.551),X,.098,.068,strap,12)
        _box(Vector3(x,3.075,-2.297),Vector3(.046,.074,.762),_rim)
    _box(Vector3(0.,1.414,3.509),Vector3(2.06,.062,.105),_rim)
    _box(Vector3(.438,1.656,3.543),Vector3(.651,.163,.126),STEEL)
    _box(Vector3(.438,1.663,3.616),Vector3(.559,.038,.026),GRAY)
    _box(Vector3(0.,.864,3.833),Vector3(.762,.089,.028),BLACK)

func _rack():
    var webbing:=Color("584832")
    # Мягкие чехлы с перетяжками на багажнике.
    for i in [-1,1]:
        var x:float=i*.408
        _box(Vector3(x,2.434,1.59),Vector3(.69,.146,.947),Color("837453"))
        _box(Vector3(x,2.515,1.58),Vector3(.57,.027,.811),Color("998660"))
        for j in [-1.,1.]:
            _box(Vector3(x,2.534,1.59+.24*j),Vector3(.71,.026,.067),webbing)
            _box(Vector3(x+.348,2.438,1.59+.24*j),Vector3(.028,.196,.067),webbing)
            _box(Vector3(x-.348,2.438,1.59+.24*j),Vector3(.028,.196,.067),webbing)
        _box(Vector3(.89*i,2.458,1.537),Vector3(.043,.057,1.12),STEEL)
        _box(Vector3(.84*i,2.229,2.259),Vector3(.15,.089,.06),RED)
        _box(Vector3(.79*i,1.37,2.448),Vector3(.106,.449,.076),_rim)
        _beam(Vector3(.78*i,1.758,-1.23),Vector3(.195*i,1.87,-1.158),.025,BLACK)
        _box(Vector3(1.122*i,.733,.02),Vector3(.189,.026,1.956),BLACK)
        for j in 9:
            _box(Vector3(1.127*i,.753,-.832+j*.211),Vector3(.155,.018,.037),GRAY)
        _box(Vector3(.897*i,1.131,-2.656),Vector3(.24,.062,.056),ORANGE)
    _box(Vector3(0.,2.307,2.285),Vector3(1.91,.083,.074),STEEL)
    _box(Vector3(0.,2.315,2.328),Vector3(.56,.047,.021),RED)
    for x in [-.36,0.,.36]:
        _box(Vector3(x,2.37,-.756),Vector3(.31,.085,.081),STEEL)
        _box(Vector3(x,2.37,-.808),Vector3(.235,.042,.042),GLOW)

func _grilles():
    _box(Vector3(0.,2.028,1.85),Vector3(.591,.034,1.42),BLACK)
    for j in 11:
        _box(Vector3(0.,2.069,1.227+.117*j),Vector3(.56,.064,.043),STEEL,Basis(X,.21))
    for s in [-1.,1.]:
        _box(Vector3(s*.619,1.253,3.155),Vector3(.078,1.21,.059),_rim)
        for j in 3:
            _box(Vector3(.64*s,.783+.466*j,3.163),Vector3(.208,.084,.085),STEEL)
        _box(Vector3(.498*s,1.038,3.168),Vector3(.034,.371,.038),GRAY)
        _box(Vector3(.69*s,2.245,2.041),Vector3(.407,.045,.295),_rim)
        for j in range(2):
            var p:=Vector3(s*1.1,2.041,.47+1.605*j)
            _box(p+Y*.099,Vector3(.046,.052,1.155),STEEL)
            for k in [-1.,1.]:
                _box(p+Z*k*.542,Vector3(.052,.185,.054),STEEL)
        for j in 7:
            _box(Vector3(1.545*s,.908,-2.584+.852*j),Vector3(.046,.047,.263),STEEL)
        _box(Vector3(.92*s,1.542,-2.81),Vector3(.48,.038,.097),STEEL,Basis(X,-.47))
    _box(Vector3(0.,1.849,3.184),Vector3(1.031,.076,.057),BLACK)
