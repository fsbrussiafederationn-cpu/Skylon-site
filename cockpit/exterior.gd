extends Node3D
## Reuse the exact cuts. No second world or viewport. The cockpit deck
## masks the nose. Only sections in front of the side window can render.
const Map=preload("res://sortie/sections.gd")
var g
var skin
var shells:Array[MeshInstance3D]=[]
var controls:Array[MeshInstance3D]=[]
var moving:Array[MeshInstance3D]=[]
var _bound:=false

func bind(game):
    g=game
    name="Outside"
    g.player.add_child(self)
    visible=false

func _piece(source:MeshInstance3D)->MeshInstance3D:
    var proxy:=MeshInstance3D.new()
    proxy.mesh=source.mesh
    proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    proxy.material_override=source.material_override
    proxy.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
    add_child(proxy)
    return proxy

func _assemble(assembly):
    skin=assembly.bodies.get(g.player)
    if not skin:return
    var shell:MeshInstance3D=skin.skin
    for i in [1,2,3,4,5,0]:
        var proxy:=_piece(skin.pieces[i])
        if proxy.mesh:
            proxy.material_override=shell.material_override
            for k in skin.material_map[i].size():
                proxy.set_surface_override_material(k,shell.get_active_material(skin.material_map[i][k]))
        shells.append(proxy)
    for h in skin.hinges:
        var part:=String(h.name)
        if part.begins_with("Door") or part.begins_with("Pilot"):continue
        if assembly._hinge_zone(skin,h) in [Map.CORE,Map.GLASS] and part not in ["Port","Starboard"]:continue
        moving.append(h)
        controls.append(_piece(h))
    if g.craft.wing:
        for original in [g.craft.wing,g.craft.wing.extra]:
            if original==null:continue
            var proxy:=MultiMeshInstance3D.new()
            proxy.multimesh=original.multimesh
            proxy.material_override=original.material_override
            proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
            add_child(proxy)
    _bound=true

func sync(show_side:bool):
    visible=show_side
    if not show_side or not g.sortie.live:return
    if not _bound:_assemble(g.sortie.live.sections)
    if not _bound:return
    var inverse:Transform3D=g.player.global_transform.affine_inverse()
    var tf:Transform3D=inverse*skin.skin.global_transform
    for i in shells.size():
        shells[i].transform=tf*skin.pieces[i+1].transform if i<5 and skin.pieces[i+1].get_parent()==skin.root else tf
        shells[i].visible=i==5 or not (skin.lost&(1<<(i+1)))
    for i in controls.size():
        controls[i].visible=moving[i].visible
        if moving[i].visible:controls[i].transform=inverse*moving[i].global_transform
