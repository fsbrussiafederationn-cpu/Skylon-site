extends RefCounted
## Editor cells span only the central survey. The falloff vanishes before
## tile boundaries, preventing gaps between the old and edited LOD meshes.
const Kit=preload("res://cockpit/shell.gd")
const Registry=preload("res://maps/registry.gd")
const N:=7
const METRES:=3900.
const BLOCKED:=[23,24,25,40]
const PALETTE:=["Ластик","Хребет","Низина","Лес","Квартал","Руины"]
const SYMBOLS:=["eraser","mountain-snow","waves","trees","building-2","brick-wall"]
var layout:=PackedByteArray()
var sculpted:=false
var baked:=false
var count:=0
var _centres:=PackedVector3Array()
var _heights:=PackedFloat32Array()

static func blank()->PackedByteArray:
    var output:=PackedByteArray()
    output.resize(N*N)
    return output

static func clean(input)->PackedByteArray:
    var output:=blank()
    if not (input is PackedByteArray or input is Array) or input.size()!=N*N:return output
    for i in output.size():
        if i not in BLOCKED and (input[i] is int or input[i] is float):
            output[i]=clampi(int(input[i]),0,PALETTE.size()-1)
    return output

static func at(i:int)->Vector2:
    return Vector2(i%N-3,i/N-3)*METRES

static func protected(point:Vector2)->bool:
    if absf(point.x)<750. and absf(point.y)<2790.:return true
    for strip in Registry.EXTRA:
        if absf(strip.x-point.x)<690. and absf(strip.y-point.y)<2150.:return true
    return false

func configure(definition):
    layout=clean(definition)
    sculpted=1 in layout or 2 in layout

func sculpt(col:int,row:int,width:int,values:PackedFloat32Array):
    if not sculpted:return
    var u:=Vector2(col*1500.-15000.,row*1500.-15000.)
    var scale:=1500./(width-1)
    for i in layout.size():
        var kind:=int(layout[i])
        if kind!=1 and kind!=2:continue
        var center:=at(i)
        if absf(center.x-u.x-750.)>2530. or absf(center.y-u.y-750.)>2530.:continue
        for n in values.size():
            var point:=u+Vector2(n%width,n/width)*scale
            var d:=center.distance_to(point)
            if d>=1750. or protected(point):continue
            var strength:=smoothstep(1750.,80.,d)
            var ridge:=1.+.098*sin(point.x*.009)+.067*cos(point.y*.012)
            var level:=values[n]+870.*ridge if kind==1 else minf(values[n],-65.)
            values[n]=lerpf(values[n],level,strength)

func populate(g):
    if baked:return
    baked=true
    var mats:=StandardMaterial3D.new()
    mats.vertex_color_use_as_albedo=true
    mats.vertex_color_is_srgb=true
    mats.cull_mode=BaseMaterial3D.CULL_DISABLED
    var rng:=RandomNumberGenerator.new()
    var kits:=[]
    for obj in 4:
        var k=Kit.new()
        if obj==0:
            k.tube(Vector3.DOWN*.06,Vector3.UP*.76,.033,.026,Color("493c32"),5)
            k.tube(Vector3.UP*.135,Vector3.UP*.89,.198,.01,Color("2e503e"),7)
            k.tube(Vector3.UP*.42,Vector3.UP,.156,.01,Color("446446"),7)
        else:
            var walls:Color=[Color.WHITE,Color("938f84"),Color("7d8a8b"),Color("76675b")][obj]
            k.box(Vector3(0.,.425,0.),Vector3(1.,1.15,.84),walls)
            if obj<3:
                k.box(Vector3.UP*1.004,Vector3(1.015,.026,.87),Color("555860"))
                k.box(Vector3(.23,1.05,.14),Vector3(.32,.08,.28),Color("8b8b83"))
                for z in [-.421,.421]:
                    for i in 6:k.box(Vector3(0.,.096+i*.145,z),Vector3(.85,.063,.012),Color("3b4e5e"))
            else:
                k.box(Vector3(-.351,1.119,.09),Vector3(.195,.31,.663),walls)
                k.box(Vector3(.27,1.026,-.355),Vector3(.43,.11,.08),walls)
        var tmp:=Node3D.new()
        var node:=k.finished(tmp,"Prototype",mats)
        kits.append(node.mesh)
        tmp.free()
    var blocks:=[[],[],[],[]]
    var batch=Node3D.new()
    batch.name="PilotDistrict"
    g.world.add_child(batch)
    for i in layout.size():
        var n:=int(layout[i])
        if n<3:continue
        rng.seed=1777+g.region*97+i
        var center:=at(i)
        var grove:=n==3
        var amount:=240 if grove else 38
        for j in amount:
            var point:=center+Vector2(rng.randf_range(-960.,960.),rng.randf_range(-960.,960.)) if grove else center+Vector2((j%7-3)*81.,(j/7-2)*81.)
            if protected(point):continue
            var y:float=g._ground(Vector3(point.x,0.,point.y))
            if y<-11.8:continue
            var at3:=Vector3(point.x,y,point.y)
            var size:=Vector3.ONE*rng.randf_range(12.,32.) if grove else Vector3(rng.randf_range(20.,51.),rng.randf_range(9.,24. if n==5 else 85.),rng.randf_range(20.,51.))
            var model:=0 if grove else rng.randi_range(1,2) if n==4 else 3
            blocks[model].append(Transform3D(Basis(Vector3.UP,rng.randf_range(0.,TAU) if grove else .0).scaled(size),at3))
            if not grove:
                _centres.append(at3)
                _heights.append(size.y)
            count+=1
    for i in 4:
        if blocks[i].is_empty():continue
        var pool:=MultiMesh.new()
        pool.transform_format=MultiMesh.TRANSFORM_3D
        pool.mesh=kits[i]
        pool.instance_count=blocks[i].size()
        for j in blocks[i].size():pool.set_instance_transform(j,blocks[i][j])
        var item:=MultiMeshInstance3D.new()
        item.multimesh=pool
        item.material_override=mats
        item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        batch.add_child(item)

func contact(previous:Vector3,next:Vector3)->bool:
    if _centres.is_empty():return false
    var cell:=Vector2i(roundi(next.x/METRES)+3,roundi(next.z/METRES)+3)
    if cell.x<0 or cell.y<0 or cell.x>=N or cell.y>=N or layout[cell.y*N+cell.x]<4:return false
    if next.distance_squared_to(previous)<.001:return false
    for i in _centres.size():
        var d:=next-_centres[i]
        if absf(d.x)<14. and absf(d.z)<13. and d.y>-.6 and d.y<_heights[i]:return true
    return false
