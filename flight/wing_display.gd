extends MultiMeshInstance3D
## Cosmetic slots in the local coordinates of the four art assets.
## The populated prefix is also the visible count, so consuming one takes
## no allocations, scene tree operations or hidden duplicate meshes.
const Art=preload("res://flight/comet.gd")
const Fleet=preload("res://fleet/catalog.gd")
const COUNT:=6
const SCALE:=.82
const ANCHORS:=[
    [Vector3(2.85,1.98,1.33),Vector3(4.05,2.31,2.1),Vector3(5.25,2.34,3.37)],
    [Vector3(2.85,1.83,.82),Vector3(4.05,1.96,2.1),Vector3(5.25,1.97,3.26)],
    [Vector3(2.85,2.06,1.22),Vector3(4.05,2.06,2.04),Vector3(5.25,2.06,2.93)],
    [Vector3(2.85,2.06,1.04),Vector3(4.05,2.1,1.84),Vector3(5.25,2.12,2.67)],
    [Vector3(.51,1.29,-1.2),Vector3(2.26,1.63,-1.),Vector3(2.96,2.05,-.2)],
    [Vector3(1.40,1.52,-.65),Vector3(2.12,1.54,-.22),Vector3(2.94,1.57,.14)]]
var capacity:=COUNT
var anchors:=PackedVector3Array()
var slots:=PackedVector3Array()
var count:int:
    get:return multimesh.visible_instance_count if multimesh else 0

func setup(id:int,distant:bool):
    var row:Array=ANCHORS[Fleet.JETS.find(id)]
    name="WingDisplay"
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    material_override=Art.enamel()
    multimesh=MultiMesh.new()
    multimesh.mesh=Art.ART
    multimesh.transform_format=MultiMesh.TRANSFORM_3D
    multimesh.instance_count=COUNT
    for i in COUNT:
        var anchor:Vector3=row[i/2]
        if i%2==0:anchor.x=-anchor.x
        anchors.append(anchor)
        slots.append(anchor)
        multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*SCALE),anchor))
    if distant:
        visibility_range_end=420.
        visibility_range_end_margin=30.
    reset()

func configure(mask:int,key:=0):
    material_override=Art.enamel(key)
    capacity=0
    for i in COUNT:
        if mask & (1<<(i/2)):
            slots[capacity]=anchors[i]
            multimesh.set_instance_transform(capacity,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*SCALE),anchors[i]))
            capacity+=1
    reset()

func reset():
    multimesh.visible_instance_count=capacity

func pop()->Vector3:
    if count==0:return Vector3.ZERO
    multimesh.visible_instance_count=count-1
    return slots[count]

func complete():
    if count<capacity:multimesh.visible_instance_count=count+1
