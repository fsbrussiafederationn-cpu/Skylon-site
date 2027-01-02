extends "res://sortie/sector.gd"
## Only the four mixed-match sites, rebuilt for an independent viewer.
## Store the patrol clock, not a second track for each moving vehicle.
const SIZE:=3+4*SITES
var _last:=PackedVector3Array()

static func capture(field)->PackedVector3Array:
    var row:=PackedVector3Array()
    var mask:=0
    for j in MAX_UNITS:
        if field._health[j]>0:mask|=1<<j
    row.resize(SIZE)
    row[0]=Vector3(field._clock,mask,field._stream)
    row[1]=field._from
    row[2]=field._target
    for i in SITES:
        var k:=3+4*i
        row[k]=Vector3(field.hp[i],field._headings[i],field._marks[i])
        row[k+1]=field._centres_of_damage[i]
        for n in 2:
            var id:=i*4+n
            if (mask&(1<<id))==0:
                var at:Vector3=field._positions[id]
                row[k+2+n]=Vector3(at.x,field._angles[id],at.z)
    return row

func prepare(region:int):
    name="RecordedSites"
    physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
    add_child(monitor)
    _assemble(region,_palette())
    # Establish the fixed positions, even for wrecks at the start of a cut.
    _move(0.,Vector3.ZERO)
    _last.resize(SITES)
    _last.fill(Vector3.INF)

func seek_frame(a:PackedVector3Array,b:PackedVector3Array,w:float,eye:Vector3,quiet:bool):
    visible=a.size()==SIZE
    if not visible:return
    if b.size()!=SIZE:b=a
    _clock=lerpf(a[0].x,b[0].x,w)
    _stream=a[0].z
    if b[0].z<=_stream:_stream=lerpf(_stream,b[0].z,w)
    _from=a[1]
    _target=a[2]
    var mask:=int(a[0].y)
    for i in SITES:
        var k:=3+4*i
        _headings[i]=lerp_angle(a[k].y,b[k].y,w)
        _roots[i].visible=centers[i].distance_squared_to(eye)<14400.*14400.
        for n in 4:
            var id:=4*i+n
            _health[id]=mask&(1<<id)
            if not _health[id] and n<2:
                var wreck:=a[k+2+n]
                _positions[id]=Vector3(wreck.x,centers[i].y+.135,wreck.z)
                _angles[id]=wreck.y
        var age:=a[k].z
        if age>=0.:age=lerpf(age,maxf(age,b[k].z),w)
        var status:=Vector3(a[k].x,age,0.)
        if status==_last[i]:continue
        _last[i]=status
        _stamp(i,int(status.x),age,a[k+1],quiet)
    _move(0.,eye)

func _stamp(i:int,value:int,age:float,at:Vector3,quiet:bool):
    hp[i]=value
    var block:Array=_blocks[i]
    var slab:ShaderMaterial=block[4]
    slab.set_shader_parameter("event_at",Vector2(at.x,at.z))
    slab.set_shader_parameter("burn",0.)
    block[2].hide()
    block[1].visible=value>2
    for part in block[0]:
        part.show()
        part.scale.y=1.
        part.position.y=0.
    if value<=0 and age>=0.:
        _collapse(i,age,quiet)
    else:_show_damage(i,true)
