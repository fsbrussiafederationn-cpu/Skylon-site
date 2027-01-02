extends RefCounted
## Local only, one folder per pilot. No object deserialization, all contents
## limited, checksummed and atomically published before retiring old clips.
const Profiles=preload("res://career/profiles.gd")
const Fleet=preload("res://fleet/catalog.gd")
const MAGIC:="PZREC2"
const LIMIT:=3*1024*1024
const BUDGET:=[8,16,32,64]

static func folder()->String:
    return Profiles.dir()+"replays/"

static func _write(path:String,payload:PackedByteArray)->Error:
    var root:=folder()
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))!=OK:return ERR_CANT_CREATE
    if payload.is_empty() or payload.size()>LIMIT:return ERR_INVALID_DATA
    var ctx:=HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(payload)
    return Profiles._atomic(root+path,ctx.finish()+payload)

static func _read(path:String):
    if path!=path.get_file() or not FileAccess.file_exists(folder()+path):return null
    var fp:=FileAccess.open(folder()+path,FileAccess.READ)
    if not fp or fp.get_length()>LIMIT+32 or fp.get_length()<=32:return null
    var hash:=fp.get_buffer(32)
    var payload:=fp.get_buffer(fp.get_length()-32)
    var ctx:=HashingContext.new()
    ctx.start(HashingContext.HASH_SHA256)
    ctx.update(payload)
    if ctx.finish()!=hash:return null
    return bytes_to_var(payload)

static func list_clips()->Array:
    var root:=folder()
    if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(root)):return []
    var files:=DirAccess.get_files_at(root)
    files.sort()
    files.reverse()
    var clips:=[]
    for f in files:
        if f.ends_with(".fly") or f.ends_with(".keep"):clips.append(f)
    return clips

static func protect(f:String)->bool:
    return DirAccess.rename_absolute(folder()+f,folder()+f.get_basename()+(".fly" if f.ends_with(".keep") else ".keep"))==OK

static func usage()->int:
    var bytes:=0
    for f in list_clips():
        var fp:=FileAccess.open(folder()+f,FileAccess.READ)
        if fp:bytes+=fp.get_length()
    return bytes

static func _valid_model(id)->bool:
    return id is int and id>=0 and id<Fleet.COUNT

static func store(data:Dictionary,limit:int)->String:
    if not _valid_model(data.get("kind")):return ""
    data["version"]=MAGIC
    var bytes:=var_to_bytes(data)
    if bytes.size()>LIMIT:return ""
    var need:=usage()+bytes.size()+32-limit*1024*1024
    var list:=list_clips()
    list.reverse()
    var discard:=[]
    for f in list:
        if need<=0:break
        if not f.ends_with(".fly"):continue
        var fp:=FileAccess.open(folder()+f,FileAccess.READ)
        if fp:
            need-=fp.get_length()
            discard.append(f)
    if need>0:return ""
    var filename:="%d-%05d-%d.fly"%[int(Time.get_unix_time_from_system()),Time.get_ticks_msec()%100000,data.kind]
    if _write(filename,bytes)!=OK:return ""
    for f in discard:
        if f!=filename:DirAccess.remove_absolute(folder()+f)
    return filename

static func read_clip(f:String)->Dictionary:
    var d=_read(f)
    if d is not Dictionary or d.get("version")!=MAGIC or not _valid_model(d.get("kind")):return {}
    if d.get("region") not in [0,1,2,3,4] or d.get("rows") is not Array or d.rows.is_empty() or d.rows.size()>680:return {}
    if d.get("actors") is not Array or d.actors.size()>20 or d.get("cuts") is not Array:return {}
    if d.get("colors",[]) is not Array or d.get("colors",[]).size() not in [0,5]:return {}
    for color in d.get("colors",[]):
        if color is not int:return {}
    if d.has("fx") and not preload("res://flight/recorded_tracks.gd").valid(d.fx,d.rows.size()):return {}
    if d.has("parts"):
        if d.parts is not Array or (not d.parts.is_empty() and d.parts.size()!=d.rows.size()):return {}
        for flags in d.parts:
            if flags is not PackedInt32Array or flags.size()>21:return {}
            for flag in flags:
                if flag<0 or flag>0x3fffff or ((flag>>8)&15)>6:return {}
    var last:=-1.
    for row in d.rows:
        if row is not Array or row.size()!=22 or row[0]<=last or not is_finite(row[0]):return {}
        if row[1] is not Transform3D or row[2] is not Transform3D or row[20] is not Array or row[20].size()>20:return {}
        if not row[1].is_finite() or not row[2].is_finite():return {}
        if row[21] is Vector2 and not row[21].is_finite():return {}
        last=row[0]
    return d

static func best(course:int,kind:int,time:float)->Array:
    if time<=0.:return []
    var data=_read("%d-%d.best"%[course,kind])
    if data is Array and data.size()>1 and absf(data.back()[0]-time)<.005:return data
    return []

static func put_best(course:int,kind:int,trail:Array)->Error:
    return _write("%d-%d.best"%[course,kind],var_to_bytes(trail))
