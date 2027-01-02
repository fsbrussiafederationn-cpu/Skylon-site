extends "res://flight/store_batch.gd"
## Cosmetic slots in the local coordinates of each fighter.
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
var _layout:=7
var broken:=false
var anchors:=PackedVector3Array()
var slots:=PackedVector3Array()
# Slot order can no longer imply the side after a wing is clipped. Remember
# the six real stations for mixed loads, ground service and replay scrubbing.
var order:=PackedByteArray([0,1,2,3,4,5])
var second_prefix:=PackedByteArray([0,0,0,0,0,0,0])
var available:=0
var _tilt:=[Transform3D.IDENTITY,Transform3D.IDENTITY]
var loaded:int:
    get:
        var mask:=0
        for i in count:mask|=1<<order[i]
        return mask
var count:int:
    get:return multimesh.visible_instance_count+(extra.multimesh.visible_instance_count if extra else 0) if multimesh else 0

func setup(id:int,distant:bool):
    var row:Array=ANCHORS[Fleet.JETS.find(id)]
    name="WingDisplay"
    init_pool(COUNT)
    for i in COUNT:
        var anchor:Vector3=row[i/2]
        if i%2==0:anchor.x=-anchor.x
        anchors.append(anchor)
        slots.append(anchor)
    if distant:
        visibility_range_end=420.
        visibility_range_end_margin=30.
    configure(7,Art.Stores.standard(id),Art.Stores.standard(id,true) if distant else 0)

func load_plan(id:int,cfg:Dictionary):
    configure(cfg.hardpoints,Art.Stores.resolve(id,cfg),Art.Stores.second(id,cfg))

func configure(mask:int,key:=0,other:=0):
    _layout=mask
    pair(key,other)
    broken=false
    var rails:=_fitted()
    _pack(rails,rails)

func _fitted()->int:
    var rails:=0
    for i in 3:
        if _layout & (1<<i):rails|=3<<(2*i)
    return rails

func _pack(usable:int,occupied:int):
    available=usable
    capacity=0
    var retained:=0
    for pass_id in 2:
        for i in COUNT:
            var bit:=1<<i
            if (usable&bit)==0 or int((occupied&bit)==0)!=pass_id:continue
            var secondary:bool=alternate!=0 and (i&1)==0
            var dest:MultiMesh=extra.multimesh if secondary else multimesh
            var prior:=second_prefix[capacity]
            var n:=prior if secondary else capacity-prior
            var station:=_at(i)
            var t:=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*SCALE),station)
            dest.set_instance_transform(n,t)
            second_prefix[capacity+1]=prior+int(secondary)
            order[capacity]=i
            slots[capacity]=station
            capacity+=1
        if not pass_id:retained=capacity
    fill(retained)

func _at(i:int)->Vector3:
    var anchor:=anchors[i]
    return _tilt[i%2]*anchor if i>=4 else anchor

func fold(side:int,delta:Transform3D):
    if _tilt[side]==delta:return
    _tilt[side]=delta
    _pack(available,loaded)

func fill(n:int,_truck:=false):
    n=clampi(n,0,capacity)
    var secondary:=second_prefix[n]
    counts(n-secondary,secondary)

func key_at(i:int)->int:
    return alternate if alternate and i>=0 and i<capacity and order[i]%2==0 else primary

func reset():
    if broken or available!=_fitted() or alternate!=0:
        broken=false
        var rails:=_fitted()
        _pack(rails,rails)
    else:fill(capacity)

func separate(side:int,tip:bool,boundary:float):
    var keep:=available
    for i in COUNT:
        var anchor:=anchors[i]
        if int(anchor.x>0.)==side and (not tip or absf(anchor.x)>=boundary):keep&=~(1<<i)
    if keep==available:return
    broken=true
    _pack(keep,loaded)

func repair():
    if not broken:return
    broken=false
    _pack(_fitted(),loaded)

func restore_load(occupied:int):
    _pack(available,occupied)

func pop()->Vector3:
    if count==0:return Vector3.ZERO
    fill(count-1)
    return slots[count]

func complete():
    if count<capacity:fill(count+1)
