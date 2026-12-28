extends Node3D
## Open departure bay on the south taxi spur. Coordinates below are relative
## to the centre of its west-facing portal. All wall, roof and truss elements
## share one box batch; the lamp lenses share another, without individual lights.
const PORTAL := Vector3(185.0, 0.0, 1380.0)
const INK := Color("222f39")
const FRAME := Color("384d5d")
const ALLOY := Color("839398")
const PANEL := Color("a6aeac")
const NAVY := Color("315369")
const GLAZING := Color("54819b")
const RUST := Color("cd5828")
const MARIGOLD := Color("f5aa3d")
const IVORY := Color("e4e6d9")
const LAMP := Color("fff3cf")
const PITCH := 0.222
var _parts: Array[Transform3D] = []
var _colors := PackedColorArray()
var _bulbs: Array[Transform3D] = []
var _emission := PackedColorArray()
var _body := StaticBody3D.new()
var _floor_mat: ShaderMaterial
var _airframe: Node3D
var _tyres: Array[Transform3D] = []
var _rim_paint := PackedColorArray()

func _find_airframe() -> void:
    for child in get_parent().get_children():
        if child is Node3D and child.has_method("reset_runway"):
            _airframe = child
            set_process(true)
            break

func _process(_delta: float) -> void:
    # Contact shading follows the rolling aircraft until clear of the bay.
    if not is_instance_valid(_airframe):
        set_process(false)
        return
    var offset := _airframe.position - PORTAL
    if offset.x < -44. or offset.y > 8. or absf(offset.z) > 31.:
        set_process(false)
        _floor_mat.set_shader_parameter("aircraft",Vector2(-90,0))
        return
    _floor_mat.set_shader_parameter("aircraft",Vector2(offset.x,offset.z))

func _ready() -> void:
    name = "DepartureHangar"
    _body.name = "Bay"
    _body.position = PORTAL
    add_child(_body)
    _floor()
    _frame()
    _cladding()
    _fixtures()
    _bay_details()
    _stand_lighting()
    _equipment()
    set_process(false)
    _find_airframe.call_deferred()
    _batch("Wheels", _tyres, _rim_paint, false)
    _tyres.clear()
    _rim_paint.clear()
    _batch("Steelwork", _parts, _colors, false)
    _batch("Lights", _bulbs, _emission, true)
    _parts.clear()
    _colors.clear()
    _bulbs.clear()
    _emission.clear()

func _batch(label: String, transforms: Array[Transform3D], colors: PackedColorArray, glow: bool) -> void:
    var paint := StandardMaterial3D.new()
    paint.vertex_color_use_as_albedo = true
    paint.vertex_color_is_srgb = true
    paint.roughness = 0.68
    paint.metallic = 0.08
    if glow:
        paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var cube: PrimitiveMesh
    if label=="Wheels":
        var cylinder := CylinderMesh.new()
        cylinder.radial_segments = 12
        cylinder.rings = 0
        cylinder.height = 1.
        cube = cylinder
        cube.material = paint
    elif glow:
        cube = BoxMesh.new()
        cube.material = paint
    else:
        cube = BoxMesh.new()
        var metal := ShaderMaterial.new()
        metal.shader = preload("res://airfield/cladding.gdshader")
        metal.set_shader_parameter("grain",preload("res://airfield/aggregate.png"))
        cube.material = metal
    var batch := MultiMesh.new()
    batch.transform_format = MultiMesh.TRANSFORM_3D
    batch.use_colors = true
    batch.mesh = cube
    batch.instance_count = transforms.size()
    for i in transforms.size():
        batch.set_instance_transform(i, transforms[i])
        batch.set_instance_color(i, colors[i])
    var instance := MultiMeshInstance3D.new()
    instance.name = label
    instance.position = PORTAL
    instance.multimesh = batch
    instance.visibility_range_end = 6900 if not glow else 2700
    if glow:
        instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(instance)

func _piece(p: Vector3, size: Vector3, color: Color, tilt := 0.0, glow := false) -> void:
    var xf := Transform3D(Basis(Vector3.RIGHT, tilt) * Basis.from_scale(size), p)
    if glow:
        _bulbs.append(xf)
        _emission.append(color)
    else:
        _parts.append(xf)
        _colors.append(color)

func _box(x: float, y: float, z: float, w: float, h: float, d: float, c: Color, glow := false) -> void:
    _piece(Vector3(x,y,z), Vector3(w,h,d), c, 0.0, glow)

func _bar(x: float, y0: float, z0: float, y1: float, z1: float, width: float, color: Color) -> void:
    _piece(Vector3(x, (y0+y1)*.5, (z0+z1)*.5), Vector3(width,width,Vector2(y1-y0,z1-z0).length()), color, -atan2(y1-y0,z1-z0))

func _solid(id: String, p: Vector3, size: Vector3, angle := 0.0) -> void:
    var shape := BoxShape3D.new()
    shape.size = size
    var collider := CollisionShape3D.new()
    collider.name = id
    collider.shape = shape
    collider.position = p
    collider.rotation.x = angle
    _body.add_child(collider)

func _floor() -> void:
    # Shader paint avoids coplanar decals. Smooth, level connection to Taxiway.
    var slab := PlaneMesh.new()
    slab.size = Vector2(102.0, 50.0)
    var shader := Shader.new()
    shader.code = """
shader_type spatial;
global uniform float flight_quality;
uniform vec2 aircraft = vec2(-90.,0.);
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec2 p;
void vertex() {
    p = VERTEX.xz + vec2(20.5, 0.0);
    POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
    POSITION.z += POSITION.w * 0.00000026;
}
float line(float d, float halfwidth, float aa) {
    return 1.0 - smoothstep(max(0.0,halfwidth-aa), halfwidth+aa, abs(d));
}
void fragment() {
    vec2 a = abs(p);
    vec3 n = texture(grain, p*.094).rgb - vec3(.5);
    float weather = texture(grain, p*vec2(.014,.028)).r-.5;
    float tracks = texture(grain, p*vec2(.037,.73)).g-.5;
    float aa = clamp(fwidth(p.y)*.65,.008,.38);
    vec2 edge = abs(fract((p+vec2(.0,3.125))/6.25)-.5)*6.25;
    float joint = line(min(edge.x,edge.y),.023,aa);
    float variation = fract(dot(floor((p+vec2(.0,3.125))/6.25),vec2(.372,.813)));
    vec3 concrete = vec3(.39,.425,.436) * (.92+.11*variation+.34*weather);
    concrete *= 1.0 - joint*.42;
    concrete *= 1.0 - line(a.y-2.65,.45+tracks,.3) * (.18+.4*tracks);
    float indoor = smoothstep(-1.,7.,p.x);
    float margins = 1.0-smoothstep(18.,24.6,a.y);
    float ao = clamp(min(70.9-p.x,24.8-a.y)*.31,0.,1.);
    float lightfield = .5+.5*cos((p.x-4.4)*.708);
    vec3 floor_tint = mix(vec3(.26,.285,.283),concrete,indoor);
    float border = line(a.y-mix(10.2,15.,smoothstep(-26.,-3.,p.x)),.155,aa);
    float stop_line = line(p.x-25.8,.14,aa)*step(a.y,2.1);
    float parking = step(19.,a.y)*step(a.y,22.7)*step(1.,p.x)*step(p.x,70.);
    float hatch = step(.58,fract((p.x+a.y)*.75))*parking;
    float rails = line(a.y-19.,.105,aa)*step(1.,p.x);
    float guide = line(a.y,.195,aa)*step(p.x,37.5);
    float arrows = line(p.x-1.28*a.y+7.,.21,aa)*step(a.y,1.56);
    float lead = max(max(guide,stop_line),max(hatch*.67, max(rails,arrows)));
    vec3 painted = mix(floor_tint, vec3(.82,.83,.77),border*.87);
    painted = mix(painted, vec3(1.,.63,.085),lead*.97);
    // Warm sky through the door, cool reflected strips under each gantry.
    float lit = mix(1.,(.52+.48*ao)*(.93+.07*margins),indoor);
    vec2 q = p-aircraft;
    float hull = dot(q*vec2(.115,.36),q*vec2(.115,.36));
    float wing = dot((q-vec2(2.,0.))*vec2(.32,.164),(q-vec2(2.,0.))*vec2(.32,.164));
    float ao_plane = 1.-.55*exp(-min(hull,wing));
    float aisles = smoothstep(17.,23.,a.y);
    float stand_offset = p.y < 0. ? abs(p.x-28.) : abs(abs(p.x-28.)-14.);
    vec2 vehicle = max(vec2(stand_offset,abs(a.y-21.55))-vec2(1.69,.75),vec2(.0));
    float contact = 1.-.65*exp(-dot(vehicle,vehicle)*2.1);
    lit *= contact*ao_plane*(1.-.28*aisles);
    float lights = smoothstep(.24,1.,lightfield)*line(a.y-7.,.38,1.9);
    vec3 fleck = vec3(.0);
    if (flight_quality>.5) {
        fleck = texture(grain,p*.86).rgb-.5;
        painted *= 1.+fleck.b*.32;
        NORMAL = normalize(NORMAL+(VIEW_MATRIX*vec4(fleck.r*.047,0.,fleck.g*.047,0.)).xyz);
    }
    ALBEDO = painted * lit * (1.0+.33*n.r+.25*n.g+.18*tracks);
    EMISSION = painted * indoor * (.10+.15*lightfield+.18*lights) * lit;
    ROUGHNESS = .69+n.g*.21;
    SPECULAR = .23;
}
"""
    var mat := ShaderMaterial.new()
    mat.shader = shader
    _floor_mat = mat
    mat.set_shader_parameter("grain",preload("res://airfield/aggregate.png"))
    slab.material = mat
    var instance := MeshInstance3D.new()
    instance.name = "Stand01"
    instance.position = PORTAL + Vector3(20.5, .119, 0)
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    instance.mesh = slab
    add_child(instance)
    _solid("Apron",Vector3(20.5,-.38,0),Vector3(102,1,50))

func _frame() -> void:
    for s in [-1,1]:
        var sign_z := float(s)
        var pitch := atan(PITCH)*sign_z
        var center := Vector3(35.5,17.05,12.85*s)
        _piece(center,Vector3(73.5,.4,26.35),NAVY,pitch)
        _solid("Roof%d"%(s+1),center,Vector3(73.5,.5,26.35),pitch)
        _solid("Shell%d"%(s+1),Vector3(35.5,7.1,24.22*s),Vector3(71.,14.2,1.55))
        for j in 17:
            _piece(center+Vector3(j*4.44-35.5,.241,0),Vector3(.09,.12,26.24),FRAME,pitch)
        for j in 8:
            var offset := (j+.5)*3.125
            _box(35.5,19.5-offset*PITCH,offset*s,71,.34,.23,INK)
        # Full-length orange overhead crane rails.
        _box(35.5,10.15,s*23.4,71,.55,.37,RUST)
        _box(35.5,10.5,s*23.4,71,.14,.67,INK)
        _box(35.5,9.82,s*23.4,71,.13,.67,MARIGOLD)
    _box(35.5,19.98,0,73.5,.33,.68,FRAME)
    for i in 9:
        var x := 0.38 + i*8.78
        _box(x,13.2,0,.40,.45,49.5,FRAME)
        _box(x,12.94,0,.60,.09,49.5,INK)
        for s in [-1,1]:
            _box(x,6.99,23.98*s,.58,13.98,.65,FRAME)
            _box(x,1.27,23.92*s,.75,2.40,.86,INK)
            for k in 4:
                _box(x,.42+k*.54,23.92*s,.76,.28,.87,MARIGOLD)
            _bar(x,19.52,0,14.05,24.65*s,.49,FRAME)
            for j in 6:
                var a := float(j*4)
                var b := a+4.0
                _bar(x,13.35,a*s,19.46-PITCH*b,b*s,.21,ALLOY)
                _bar(x,13.35,b*s,19.46-PITCH*b,b*s,.17,FRAME)
    # A clear 45 m aperture under the lintel.
    _solid("Lintel",Vector3(.24,13.58,0),Vector3(.9,1.52,49.5))
    _box(-.12,13.56,0,.62,1.44,49.8,NAVY)
    _box(-.47,12.98,0,.15,.23,49.8,RUST)
    _box(-.47,14.21,0,.15,.16,49.8,ALLOY)
    _solid("Rear",Vector3(70.81,10,0),Vector3(.4,20.,50.))

func _cladding() -> void:
    for s in [-1,1]:
        _box(35.5,7.09,24.72*s,71,14.15,.42,PANEL)
        _box(35.5,1.67,24.72*s,71,3.28,.53,NAVY)
        _box(35.5,3.42,24.72*s,71,.34,.56,RUST)
        for j in 70:
            _box(.75+j,7.08,24.72*s,.077,13.91,.51,ALLOY)
        for i in 8:
            var x := 4.77+i*8.78
            _box(x,8.0,24.72*s,7.94,2.63,.61,FRAME)
            _box(x,8.0,24.72*s,7.62,2.36,.64,GLAZING)
            _box(x,7.33,24.72*s,7.62,.24,.68,Color("bdd9da"),true)
            for j in 6:
                _box(x+(j-2.5)*1.12,8.0,24.72*s,.079,2.4,.74,FRAME)
            _box(x,8.,24.72*s,7.91,.08,.72,FRAME)
        # Retracted sliding door leaves.
        _box(-.43,6.39,s*25.39,.38,12.75,5.55,NAVY)
        _solid("Door%d"%(s+1),Vector3(-.43,6.39,s*25.39),Vector3(.38,12.75,5.55))
        _box(-.43,6.48,s*22.65,.5,12.70,.22,RUST)
        for j in 22:
            _box(-.43,.44+j*.56,s*25.45,.42,.085,5.2,FRAME)
        _box(-.43,3.49,s*25.45,.49,.5,5.2,RUST)
        _box(-.52,11.50,s*22.50,.64,.59,.22,INK)
        _box(-.52,11.50,s*22.50,.69,.32,.26,Color("66edac"),true)
    _box(70.78,7.1,0,.46,14.2,49.6,PANEL)
    _box(70.78,1.82,0,.57,3.5,49.6,NAVY)
    for i in 25:
        var h := 5.79-absf(i-12.)*.444
        _box(70.78,14.1+h*.5,(i-12)*2,.41,h,2.,PANEL)
        _box(-.08,14.1+h*.5,(i-12)*2,.48,h,2.,PANEL)
    # Gable louvres and beacon.
    _box(-.44,16.14,0,.32,2.42,8,INK)
    for i in 8:
        _box(-.64,15.2+i*.27,0,.16,.12,7.8,ALLOY)
    _box(1.0,20.44,0,.19,1.25,.19,INK)
    _box(1.0,21.10,0,.32,.38,.32,Color("ff4121"),true)

func _fixtures() -> void:
    for i in 8:
        var x := 4.77+i*8.78
        for z in [-17,-7,7,17]:
            for dx in [-1.47,1.47]:
                var h := 19.55-absf(z)*PITCH
                _box(x+dx,(h+12.44)*.5,z,.055,h-12.44,.055,INK)
            _box(x,12.39,z,3.59,.23,.55,FRAME)
            _box(x,12.23,z,3.32,.16,.44,LAMP,true)
    for s in [-1,1]:
        for x in [9.,35.,61.]:
            # Workshop entrance, cabinets and low service carts outside the taxi corridor.
            _box(x+2.,1.4,24.35*s,1.85,2.65,.2,INK)
            _box(x+2.,1.36,24.2*s,1.59,2.50,.16,NAVY)
            _box(x+2.,2.,24.1*s,1.15,.53,.12,GLAZING)
            _box(x+2.,2.97,24.18*s,.85,.29,.12,Color("56d4a0"),true)
            _box(x+.23,1.,22.9*s,1.81,1.47,1.07,RUST)
            for j in 4:
                _box(x+.23,.53+j*.295,22.33*s,1.67,.075,.09,INK)
            _box(x+.23,1.8,22.9*s,1.94,.13,1.22,ALLOY)
            _box(x+.23,.23,22.9*s,1.66,.25,.96,INK)

func _bay_details() -> void:
    # Continue the painted centreline over the existing taxi strip up to its bend.
    _box(-37.69,.132,0,14.4,.009,.39,Color("f0b548"))
    for s in [-1,1]:
        # Flush shoulder markers and a set of yellow/black exclusion bands.
        for x in [-12.,-23.]:
            _box(x,.15,11.50*s,.82,.16,.42,INK)
            _box(x,.25,11.50*s,.43,.09,.26,Color("7edcff"),true)
        for j in 6:
            _box(-.43,4.2+j*1.10,22.64*s,.56,.47,.25,INK)
        # Workbench and wall-mounted tool board. Keep the centre 40 metres clear.
        for x in [20.,46.]:
            _box(x,2.1,24.26*s,5.6,1.9,.22,FRAME)
            _box(x,2.86,24.11*s,5.6,.15,.46,INK)
            _box(x,2.78,23.98*s,3.8,.08,.19,LAMP,true)
            _box(x,1.17,23.71*s,5.6,.16,1.3,ALLOY)
            _box(x,.62,23.75*s,5.4,1.03,1.13,FRAME)
            for k in 6:
                _box(x-2.25+k*.9,.64,23.16*s,.82,.83,.09,RUST if k < 2 else NAVY)
                _box(x-2.25+k*.9,.96,23.09*s,.38,.07,.07,ALLOY)
                _box(x-1.6+k*.53,1.9,24.08*s,.14,.57+k*.055,.12,ALLOY)
        # Recessed rear service doors, safety rails and amber access lamps.
        _box(70.37,3.26,14.1*s,.3,6.37,9.5,FRAME)
        _box(70.11,3.12,14.1*s,.3,6.0,8.35,ALLOY)
        for i in 12:
            _box(69.95,.36+i*.49,14.1*s,.05,.058,8.32,FRAME)
        _box(70,4.42,14.1*s,.20,.63,8.11,GLAZING)
        _box(70,6.89,14.1*s,.3,.18,2.46,LAMP,true)
        for dz in [-4.6,4.6]:
            _box(69.25,.84,14.1*s+dz,.26,1.48,.26,MARIGOLD)
            _box(69.25,1.26,14.1*s+dz,.27,.25,.27,INK)
        _box(70.23,7.11,s*7.7,.4,14,.62,FRAME)
        # Inward pointing door chevrons, visible on return.
        for j in 2:
            var y := 6.24+j*2.85
            _bar(-.72,y-1.05,26.45*s,y,24.65*s,.37,IVORY)
            _bar(-.72,y+1.05,26.45*s,y,24.65*s,.37,IVORY)
    # Large painted 01 on the rear wall, visible with the doors fully open.
    _box(70.3,7.12,0,.4,8.24,13.4,NAVY)
    _box(70.05,3.13,0,.14,.37,13.36,RUST)
    for z in [-3.6,-.46,3.2]:
        _box(70,7.12,z,.23,5.42,.84,IVORY)
    for y in [4.83,9.41]:
        _box(70,y,-2.03,.22,.84,3.1,IVORY)
    _bar(70.0,8.10,1.22,9.40,3.06,.83,IVORY)

func _stand_lighting() -> void:
    # One soft key for the parked model; fades out when leaving the apron.
    var light := SpotLight3D.new()
    light.name = "StandFill"
    light.position = PORTAL + Vector3(41.5, 12.21, 1.15)
    light.rotation = Vector3(deg_to_rad(-65.0), PI*.5, 0)
    light.light_color = Color("fff8ea")
    light.light_energy = 6.4
    light.light_specular = .28
    light.spot_angle = 61.0
    light.spot_angle_attenuation = 1.5
    light.spot_range = 25.0
    light.spot_attenuation = .8
    light.shadow_enabled = false
    light.distance_fade_enabled = true
    light.distance_fade_begin = 64.
    light.distance_fade_length = 36.
    add_child(light)

func _wheel(x: float, y: float, z: float, diameter: float, length: float, c: Color):
    var axle := Basis(Vector3.RIGHT,PI*.5) * Basis.from_scale(Vector3(diameter,length,diameter))
    _tyres.append(Transform3D(axle,Vector3(x,y,z)))
    _rim_paint.append(c)

func _equipment():
    # A tow tractor and a pair of parked electrical carts beyond the hatching.
    # All parts stay off the 40 m wide main taxi corridor.
    var tire := Color("1d2226")
    for p in [Vector2(14.,21.55),Vector2(28.,-21.58),Vector2(42.,21.52)]:
        var x: float = p.x
        var z: float = p.y
        _box(x,.58,z,4.35,.61,1.91,INK)
        _box(x,.98,z,4.41,.63,2.03,MARIGOLD)
        _box(x,.54,z,4.67,.33,1.9,tire)
        for t in [-1,1]:
            for side in [-1,1]:
                _wheel(x+1.43*t,.61,z+side*1.03,.96,.35,tire)
                _wheel(x+1.43*t,.61,z+side*1.21,.47,.06,ALLOY)
                _box(x+2.23*t,1.,z+side*.78,.10,.26,.23,LAMP,true)
                _box(x+1.5*t,1.32,z+side*1.02,1.33,.12,.43,IVORY)
        if x==14.:
            _box(x+.79,1.9,z,1.92,1.34,1.94,GLAZING)
            _box(x+.79,2.57,z,2.16,.22,2.09,IVORY)
            for t in [-1,1]:
                _box(x+.79+t*.93,1.93,z,.13,1.15,2.03,FRAME)
                _box(x+.79,1.93,z+t*.978,.11,1.15,.08,FRAME)
            _box(x+.35,2.8,z,.21,.28,.21,MARIGOLD,true)
        else:
            _box(x,1.84,z,3.8,1.21,1.9,ALLOY)
            _box(x,2.47,z,3.94,.09,1.98,IVORY)
            for j in 9:
                _box(x-1.42+.17*j,1.87,z,.085,.73,1.94,INK)
            _box(x+.79,1.89,z,.96,.71,1.93,FRAME)
            _box(x+.74,2.,z,.53,.12,1.95,Color("98dfcb"),true)
    # Low runway boards are outside the paved shoulder, facing the departure.
    for side in [-1,1]:
        var z:float=20.7*side
        var x:float=-108.
        _box(x,1.34,z,.34,1.65,4.74,INK)
        _box(x+.16,1.34,z,.15,1.44,4.54,Color("b53123"),true)
        for k in [-1,1]:
            _box(x,.26,z+k*1.43,.22,.52,.22,FRAME)
            var cz:=z+float(k)*.89
            for y in [.86,1.34,1.82]:
                _box(x+.27,y,cz,.09,.16,.91,IVORY,true)
        _box(x+.27,1.34,z+.48,.09,1.1,.17,IVORY,true)
        _box(x+.27,1.34,z-.48,.09,1.1,.17,IVORY,true)
        _box(x+.27,1.1,z-1.30,.09,.55,.17,IVORY,true)
