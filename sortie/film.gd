extends RefCounted
## Compact, optional PZREC2 extension. Old recordings retain their 22 columns.
## A 45 s air battle adds less than 60 KB of numeric surface/visibility masks.
const Sections=preload("res://sortie/sections.gd")
const Fleet=preload("res://fleet/catalog.gd")
const HIDDEN:=128
var shapes=Sections.new()
var planes:Array[Node3D]=[]
var previous:=PackedInt32Array()
var _mix:=PackedInt32Array()

static func flags(actor:Node3D,model)->int:
    var cut:=int(actor.get_meta("detached",0))&126
    var mask:=cut if actor.visible else cut|HIDDEN
    var stock:int=model.wing.count if model and model.wing else 0
    var off:int=model.engine_out if model else 0
    var rails:int=model.wing.loaded if stock else 0
    var bent:=int(actor.get_meta("bent",0))&3
    return mask|(stock<<8)|((off&3)<<12)|(rails<<14)|(bent<<20)

static func capture(g)->PackedInt32Array:
    var row:=PackedInt32Array()
    if not g.get("sortie") or not g.sortie.live or not g.craft:return row
    row.append(flags(g.player,g.craft))
    if g.traffic:
        for actor in g.traffic.bots:
            row.append(flags(actor,actor.get_child(0)))
    elif g.sortie.live.rescue:
        var mate=g.sortie.live.rescue.mate
        row.append(flags(mate,mate))
    return row

func setup(primary,others:Array,tape:Array):
    planes.append(primary)
    for o in others:planes.append(o)
    previous.resize(planes.size())
    previous.fill(-1)
    _mix.resize(planes.size())
    # Slice a mesh once only if any frame of the clip needs a missing part.
    for f in tape:
        for n in mini(f.flags.size(),planes.size()):_mix[n]|=f.flags[n]
    primary.add_child(shapes)
    for i in planes.size():
        var m=planes[i]
        if _mix[i]&0x30007e:shapes.bind(m,m)
        if _mix[i]&0xf00 and Fleet.jet(m.model_id) and not m.wing:m.show_slots(i!=0)

func seek(mask:PackedInt32Array):
    for i in mini(planes.size(),mask.size()):
        var m=planes[i]
        var f:=mask[i]
        if previous[i]==f:continue
        previous[i]=f
        m.visible=(f&HIDDEN)==0
        if _mix[i]&0x30007e:
            shapes.bend(m,(f>>20)&3)
            shapes.display(m,f&126)
        m.engine_out=(f>>12)&3
        if m.wing:
            var count:=(f>>8)&15
            if m.wing.broken:m.wing.repair()
            if f&30:
                for side in 2:
                    if f&(8<<side):m.wing.separate(side,false,0.)
                    elif f&(2<<side):m.wing.separate(side,true,Fleet.SPAN[m.model_id]*.333)
            var rails:=(f>>14)&63
            if rails:m.wing.restore_load(rails)
            else:m.wing.fill(mini(m.wing.capacity,count))
