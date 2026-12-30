extends MultiMeshInstance3D
## Pool the common case in one draw. A second draw is only needed when the
## pilot chooses alternating pairs. Switches happen in the planner, not per shot.
const Comet=preload("res://flight/comet.gd")
var primary:=0
var alternate:=0
var extra:MultiMeshInstance3D

func _bind(node:MultiMeshInstance3D,key:int):
    node.material_override=Comet.enamel(key)
    node.multimesh.mesh=Comet.shape(key)

func init_pool(limit:int):
    cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    multimesh=MultiMesh.new()
    multimesh.transform_format=MultiMesh.TRANSFORM_3D
    multimesh.mesh=Comet.ART
    multimesh.instance_count=limit
    multimesh.visible_instance_count=0

func pair(key:int,other:=0):
    primary=key
    alternate=other if other!=key else 0
    _bind(self,key)
    if alternate:
        if not extra:
            extra=MultiMeshInstance3D.new()
            extra.name="SecondType"
            extra.cast_shadow=cast_shadow
            extra.visibility_range_end=visibility_range_end
            extra.visibility_range_end_margin=visibility_range_end_margin
            extra.physics_interpolation_mode=physics_interpolation_mode
            extra.multimesh=MultiMesh.new()
            extra.multimesh.transform_format=MultiMesh.TRANSFORM_3D
            extra.multimesh.mesh=Comet.shape(other)
            extra.multimesh.instance_count=multimesh.instance_count
            extra.multimesh.visible_instance_count=0
            add_child(extra)
        _bind(extra,other)
    counts(0,0)

func counts(first:int,second:int):
    if multimesh.visible_instance_count!=first:multimesh.visible_instance_count=first
    if extra and extra.multimesh.visible_instance_count!=second:extra.multimesh.visible_instance_count=second

# Positions on the truck are stored in the reverse order of wing slots.
func slot(i:int,t:Transform3D,truck:=false):
    if not alternate:multimesh.set_instance_transform(i,t)
    elif (i%2==1)==truck:extra.multimesh.set_instance_transform(i/2,t)
    else:multimesh.set_instance_transform(i/2,t)

func fill(n:int,truck:=false):
    var secondary:=((n+int(not truck))/2) if alternate else 0
    counts(n-secondary,secondary)
