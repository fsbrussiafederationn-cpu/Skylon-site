extends RefCounted
## Optional tracks on PZREC2. The first retained frame has a complete state,
## so a cut starting partway through a burst can play without earlier frames.
const CHANNELS:=["hot","remote","objects","field","fragments"]

static func append(tracks:Dictionary,index:int,frame):
    for key in CHANNELS:
        var sample:PackedVector3Array=frame.get(key)
        if not tracks.has(key):
            if sample.is_empty():continue
            tracks[key]=[]
        var list:Array=tracks[key]
        if list.is_empty() or sample!=list.back()[1]:
            list.append([index,sample])

static func apply(tracks:Dictionary,frames:Array):
    for key in tracks:
        var list:Array=tracks[key]
        var cursor:=0
        for i in frames.size():
            if cursor<list.size() and int(list[cursor][0])==i:cursor+=1
            if cursor>0:frames[i].set(key,list[cursor-1][1])

static func valid(tracks,rows:int)->bool:
    if tracks is not Dictionary or tracks.size()>CHANNELS.size():return false
    for key in tracks:
        var list=tracks[key]
        if key not in CHANNELS or list is not Array or list.size()>rows:return false
        var prev:=-1
        for entry in list:
            if entry is not Array or entry.size()!=2 or entry[0] is not int:return false
            if entry[0]<=prev or entry[0]>=rows or entry[1] is not PackedVector3Array:return false
            prev=entry[0]
            if not _packet(key,entry[1]):return false
    return true

static func _packet(key:String,packet:PackedVector3Array)->bool:
    if packet.is_empty():return true
    if packet.size()>192:return false
    for v in packet:
        if not v.is_finite() or v.length_squared()>4.e12:return false
    match key:
        "field":
            if packet.size()!=19 or packet[0].y<0. or packet[0].y>65535.:return false
            for i in 4:
                var state:=packet[3+4*i]
                if state.x<0. or state.x>4. or state.x!=floorf(state.x):return false
        "fragments":
            if packet.size()>50 or packet.size()%5!=0:return false
            for i in range(0,packet.size(),5):
                var tag:=packet[i]
                if tag!=tag.floor() or tag.x<0. or tag.x>=10. or tag.y<0. or tag.y>20. or tag.z<1. or tag.z>6.:return false
                var b:=Basis(packet[i+2],packet[i+3],packet[i+4])
                if b.determinant()<.0000001 or b.get_scale().length_squared()>10000.:return false
        "objects":
            if packet.size()!=13:return false
            for k in 3:
                var flag:=packet[0][k]
                if flag<0. or flag>5000.:return false
                if flag==0.:continue
                var b:=Basis(packet[2+k*4],packet[3+k*4],packet[4+k*4])
                if b.determinant()<.0000001 or b.get_scale().length_squared()>10000.:return false
        _:
            if packet.size()%4!=0:return false
            for k in range(0,packet.size(),4):
                if packet[k].y<=0. or packet[k].y>5. or packet[k].z<0. or packet[k].z>=96.:return false
    return true
