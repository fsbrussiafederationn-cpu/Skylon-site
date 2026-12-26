extends TextureRect
## В режиме 4K мир рисуется в отдельную текстуру UHD. Интерфейс и касания
## остаются на основном экране. На широком телефоне обрезаются верх и низ.
const UHD := Vector2i(3840,2160)
var surface:=SubViewport.new()
var lens:=Camera3D.new()
var active:=false

func _ready():
 expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
 surface.size=Vector2i(8,8)
 surface.render_target_update_mode=SubViewport.UPDATE_DISABLED
 surface.handle_input_locally=false
 surface.msaa_3d=Viewport.MSAA_DISABLED
 surface.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 add_child(surface)
 surface.add_child(lens)
 lens.keep_aspect=Camera3D.KEEP_HEIGHT
 lens.make_current()
 texture=surface.get_texture()
 hide()

func enable(value:bool):
 if active==value:return
 active=value
 visible=active
 get_viewport().disable_3d=active
 if active:
  surface.size=UHD
  surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  sync()
 else:
  surface.render_target_update_mode=SubViewport.UPDATE_DISABLED
  surface.size=Vector2i(8,8)

func sync():
 if not active:return
 var camera:=get_viewport().get_camera_3d()
 if camera==null:return
 var aspect:=get_viewport().get_visible_rect().size.aspect()
 var half:=tan(deg_to_rad(camera.fov)*.5)
 if camera.keep_aspect==Camera3D.KEEP_WIDTH:half/=aspect
 half*=maxf(1.,aspect/Vector2(UHD).aspect())
 lens.fov=rad_to_deg(2.*atan(half))
 lens.near=camera.near
 lens.far=camera.far
 lens.global_transform=camera.get_global_transform_interpolated()
