extends RefCounted
## Existing saves remain in place. Only profile 2 and profile 3 use subdirectories.
const INDEX:="user://pilot.slot"
const MAIN:="pilot.cfg"
const BACKUP:="pilot.prev.cfg"
const TRANSFER:="user://pilot-transfer.pzpilot"
const STAMP:="PZP-1"
const MAX_BYTES:=4194304

static func current()->int:
    return clampi(FileAccess.get_file_as_string(INDEX).to_int(),0,2) if FileAccess.file_exists(INDEX) else 0

static func dir(slot:=-1)->String:
    if slot<0:slot=current()
    return "user://" if slot==0 else "user://pilots/%d/"%slot

static func _atomic(path:String,data:PackedByteArray)->Error:
    var temp:=path+".new"
    var f:=FileAccess.open(temp,FileAccess.WRITE)
    if f==null:return FileAccess.get_open_error()
    var ok:=f.store_buffer(data)
    f.flush()
    ok=ok and f.get_error()==OK
    f.close()
    if not ok or FileAccess.get_file_as_bytes(temp)!=data:return ERR_FILE_CANT_WRITE
    return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))

static func select(slot:int)->Error:
    if slot not in [0,1,2]:return ERR_PARAMETER_RANGE_ERROR
    var e:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir(slot)))
    if e!=OK:return e
    return _atomic(INDEX,str(slot).to_utf8_buffer())

static func _valid(c:ConfigFile)->bool:
    if not c.has_section("pilot"):return false
    for key in ["xp","gold","kind"]:
        if not c.has_section_key("pilot",key) or c.get_value("pilot",key) is not int:return false
    if c.get_value("pilot","callsign","") is not String:return false
    if c.get_value("pilot","service",{}) is not Dictionary:return false
    return true

static func read(c:ConfigFile)->Error:
    var path:=dir()
    if c.load(path+MAIN)==OK and _valid(c):return OK
    c.clear()
    if c.load(path+BACKUP)==OK and _valid(c):return OK
    c.clear()
    return ERR_FILE_NOT_FOUND

static func write(c:ConfigFile)->Error:
    if not _valid(c):return ERR_INVALID_DATA
    var path:=dir()
    var next:=c.encode_to_text().to_utf8_buffer()
    var previous:=ConfigFile.new()
    if FileAccess.file_exists(path+MAIN):
        var old:=FileAccess.get_file_as_bytes(path+MAIN)
        if old==next:return OK
        if previous.parse(old.get_string_from_utf8())==OK and _valid(previous):
            var e:=_atomic(path+BACKUP,old)
            if e!=OK:return e
    return _atomic(path+MAIN,next)

static func peek(slot:int,previous:=false)->Dictionary:
    var path:=dir(slot)+(BACKUP if previous else MAIN)
    var c:=ConfigFile.new()
    if c.load(path)!=OK or not _valid(c):return {}
    return {"sign":str(c.get_value("pilot","callsign","Сокол")).left(14),"xp":int(c.get_value("pilot","xp",0)),"gold":int(c.get_value("pilot","gold",0)),"date":Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(path),true).left(16)}

static func previous()->ConfigFile:
    var c:=ConfigFile.new()
    if c.load(dir()+BACKUP)==OK and _valid(c):return c
    return null

static func digest(data:PackedByteArray)->PackedByteArray:
    var hash:=HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(data)
    return hash.finish()

static func export_data(c:ConfigFile)->PackedByteArray:
    var body:={}
    for section in c.get_sections():
        var row:={}
        for key in c.get_section_keys(section):row[key]=c.get_value(section,key)
        body[section]=row
    var raw:=var_to_bytes(body)
    return STAMP.to_ascii_buffer()+digest(raw)+raw

static func transfer_out(path:String)->Error:
    var c:=ConfigFile.new()
    if read(c)!=OK:return ERR_FILE_NOT_FOUND
    var data:=export_data(c)
    if path.begins_with("user://"):return _atomic(path,data)
    var f:=FileAccess.open(path,FileAccess.WRITE)
    if not f:return FileAccess.get_open_error()
    var ok:=f.store_buffer(data)
    f.flush()
    ok=ok and f.get_error()==OK
    f.close()
    return OK if ok else ERR_FILE_CANT_WRITE

static func _valid_transfer(sections:Dictionary)->bool:
    # Validate the structure before a transfer can be confirmed. In particular
    # never let a truncated legacy file masquerade as a new tablet profile.
    var p:Dictionary=sections.pilot
    var d:Dictionary=p.get("service",{})
    var tablet:Dictionary=sections.get("tablet",{})
    if tablet.get("preferences") is not Dictionary or not sections.has("logbook"):return false
    for module in tablet.preferences.values():
        if module is not Dictionary:return false
    if d.get("fleet") is not Array or d.fleet.size()!=3:return false
    if d.get("serial") is not String or not d.serial.is_valid_int() or d.serial.length()!=10:return false
    for item in d.fleet:
        if item is not Dictionary or item.get("looks") is not Dictionary:return false
        if item.get("first","") is not String:return false
        for style in item.looks.values():
            if style is not Dictionary or style.get("label",false) is not bool:return false
            for key in ["skin","number","polish","body","tail","wing","helmet","crest"]:
                var n=style.get(key,0)
                if n is not int or n<0 or n>(99 if key=="number" else 3 if key=="crest" else 8):return false
    if d.get("personal")!=null:
        if d.personal is not Dictionary:return false
        for key in ["min","land","deadline"]:
            if d.personal.get(key) is not int:return false
    if d.get("zones") is not Dictionary or d.get("history") is not Dictionary:return false
    for region in d.zones.values():
        if region is not Dictionary:return false
        for mask in region.values():
            if mask is not int:return false
    for day in d.history.values():
        if day is not Dictionary or day.get("last","") is not String:return false
        for k in day:
            if k!="last" and day[k] is not int:return false
    return true

static func transfer_in(path:String)->ConfigFile:
    var f:=FileAccess.open(path,FileAccess.READ)
    if not f or f.get_length()>MAX_BYTES or f.get_length()<42:return null
    if f.get_buffer(5)!=STAMP.to_ascii_buffer():return null
    var expected:=f.get_buffer(32)
    var bytes:=f.get_buffer(f.get_length()-37)
    if expected!=digest(bytes):return null
    # bytes_to_var rejects object construction. No text from an imported
    # profile is interpreted as GDScript or as a resource path.
    var sections=bytes_to_var(bytes)
    if not sections is Dictionary or not sections.has("pilot"):return null
    var local:=ConfigFile.new()
    if read(local)!=OK:return null
    var out:=ConfigFile.new()
    for section in sections:
        if section not in ["pilot","logbook","tablet","sortie"] or not sections[section] is Dictionary:return null
        for key in sections[section]:
            if key is not String or not local.has_section_key(section,key):return null
            var value=sections[section][key]
            var ref=local.get_value(section,key)
            if typeof(value)!=typeof(ref) and not (ref is float and value is int):return null
            out.set_value(section,key,value)
    if not _valid(out) or not _valid_transfer(sections):return null
    var root:Dictionary=sections.pilot
    if root.get("kind",-1) not in [0,1,2]:return null
    if root.get("callsign","").strip_edges().is_empty():return null
    if root.get("mix_values",[]).size()!=8 or root.get("records_time",[]).size()!=3:return null
    return out
