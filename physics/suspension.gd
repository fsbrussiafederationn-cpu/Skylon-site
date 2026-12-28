extends RefCounted
## Wheel offsets relative to the original animations. All translations must
## start from the current steering/retraction pose, including when scrubbing.
static func _compress(strut:MeshInstance3D,travel:float,tyre_y:float):
    # The upper pivot stays still. The axle follows the wheel centre without
    # scaling the tyre or affecting the surface animation when gear folds.
    var anchor:float=strut.get_aabb().end.y
    var shrink:float=1.-clampf(travel/maxf(.25,anchor-tyre_y),-.2,.25)
    strut.transform=Transform3D(Basis.IDENTITY.scaled(Vector3(1.,shrink,1.)),Vector3.UP*anchor*(1.-shrink))

static func pose(craft,legs:Vector3):
    if not is_instance_valid(craft) or craft._parts.is_empty():return
    var parts:Dictionary=craft._parts
    if craft.model_id in [11,12]:
        craft.roll_wheels(0.)
        parts.WheelL.position.y+=legs.x
        parts.WheelR.position.y+=legs.y
        parts.WheelN.position.y+=legs.z
    elif craft._kind==2:
        craft.roll_wheels(0.)
        # The biplane has a common axle. Tilt the axle about its centre.
        var axle:Transform3D=parts.Wheels.transform
        var twist:=Basis(Vector3.BACK,clampf((legs.y-legs.x)*.5,-.105,.105))
        var pivot:Vector3=craft.MAIN_AXLE
        var shift:=Vector3.UP*(legs.x+legs.y)*.5
        parts.Wheels.transform=Transform3D(twist,pivot-twist*pivot+shift)*axle
        parts.TailWheel.position.y+=legs.z
    else:
        var extended:bool=craft._travel>=.999
        if extended:
            parts.LegL.transform=Transform3D.IDENTITY
            parts.LegR.transform=Transform3D.IDENTITY
            craft._gear.transform=Transform3D.IDENTITY
        craft.roll_wheels(0.)
        if extended and not legs.is_zero_approx():
            var axle_y:=.43 if craft._kind==0 else .488
            _compress(parts.LegL,legs.x,axle_y)
            _compress(parts.LegR,legs.y,axle_y)
            _compress(craft._gear,legs.z,.25 if craft._kind==0 else .304)
        parts.WheelL.position.y+=legs.x
        parts.WheelR.position.y+=legs.y
        parts.WheelN.position.y+=legs.z
