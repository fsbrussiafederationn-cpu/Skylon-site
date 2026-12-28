extends RefCounted
## Pixels for 3D only. Keep the HUD and touch hitboxes in logical coordinates.
const LIMITS := [30,60,90,120]
const NAMES := ["HD","Full HD","QHD","4K"]
const BOUNDS := [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3840,2160)]
static func dimensions(tier:int, physical:Vector2i) -> Vector2i:
    var box:Vector2i=BOUNDS[clampi(tier,0,3)]
    if physical.x<200 or physical.y<200:return box
    var factor:=minf(float(box.x)/physical.x,float(box.y)/physical.y)
    # No extra pixels on small panels unless the user opted into supersampling.
    if tier<2: factor=minf(1.,factor)
    return Vector2i(roundi(physical.x*factor*.5)*2,roundi(physical.y*factor*.5)*2)

static func apply_rate(limit:int):
    Engine.max_fps=limit
    if DisplayServer.get_name()=="headless":return
    if not OS.has_feature("android"):
        DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if limit>60 else DisplayServer.VSYNC_ENABLED)
        return
    # Android 15+ can request the actual window refresh rate. Battery saver,
    # panel modes and Android's game dashboard can still cap it independently.
    if OS.get_version().get_slice(".",0).to_int()<15 or not Engine.has_singleton("AndroidRuntime"):return
    var runtime=Engine.get_singleton("AndroidRuntime")
    if runtime==null or not runtime.has_method("createRunnableFromGodotCallable"):return
    var activity=runtime.getActivity()
    if activity==null:return
    var request:=func():
        var window=activity.getWindow()
        if window!=null and not activity.isFinishing():
            window.getDecorView().setRequestedFrameRate(float(limit))
    activity.runOnUiThread(runtime.createRunnableFromGodotCallable(request))

static func format_time(secs:float) -> String:
    if secs<=0.:return "—"
    var ms:=roundi(secs*100.)
    return "%02d:%02d.%02d"%[ms/6000,(ms/100)%60,ms%100]
