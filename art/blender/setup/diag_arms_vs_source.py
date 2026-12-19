"""Diagnostika: směry paží převedených klipů *_tripo proti surovému zdroji (zombie_<klip>.glb).
Pro 5 snímků klipu vypíše nejmenší úhel (stupně) mezi segmenty paže stavbaře a zdroje (po otočení o 180° kolem Z),
oddělně levá/pravá, a výšku ruky vůči rameni. Spuštění: blender -b --disable-autoexec -P tento_soubor.py
Nahodilé klipy mají shodu do ~15° (nejmenší vzdálenost přes snímky zdroje po 3), systematická chyba = zrcadlení / osa."""
import bpy, math, sys
from mathutils import Vector
M="C:/Users/reath/Projects/zdz-retarget/"
clips=["idle","look_around","grab","feed","sniff","bump","lunge","attack"]
def segs_src(o,f):
    bpy.context.scene.frame_set(f)
    P=lambda n:o[n].matrix_world.to_translation()
    t=Vector((-1,-1,1))
    r={}
    for s,S in (("l","Left"),("r","Right")):
        a,b,c=P(S+"Arm"),P(S+"ForeArm"),P(S+"Hand")
        r["up_"+s]=Vector((-(b-a).x,-(b-a).y,(b-a).z)).normalized()
        r["fo_"+s]=Vector((-(c-b).x,-(c-b).y,(c-b).z)).normalized()
    return r
res={}
for c in clips:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=M+f"art/source/tripo/motion/zombie_{c}.glb")
    o={x.name:x for x in bpy.data.objects}
    act=bpy.data.actions[0]; f0,f1=int(act.frame_range[0]),int(act.frame_range[1])
    S=[segs_src(o,f) for f in range(f0,f1+1,3)]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=M+"game/assets/models/stavbar_zombie.glb")
    arm=next(x for x in bpy.data.objects if x.type=="ARMATURE")
    a=next(a for a in bpy.data.actions if a.name.startswith(c+"_tripo"))
    arm.animation_data.action=a
    if a.slots: arm.animation_data.action_slot=a.slots[0]
    mw=arm.matrix_world; g0,g1=int(a.frame_range[0]),int(a.frame_range[1])
    out={}
    for k in range(5):
        f=g0+(g1-g0)*k//4
        bpy.context.scene.frame_set(f)
        pb=arm.pose.bones
        H=lambda n:mw@pb[n].head
        row={}
        for s in "lr":
            u=(H("forearm_"+s)-H("upper_arm_"+s)).normalized(); fo=(H("hand_"+s)-H("forearm_"+s)).normalized()
            row[s]=(round(min(math.degrees(u.angle(x["up_"+s])) for x in S)),round(min(math.degrees(fo.angle(x["fo_"+s])) for x in S)),
                    round(H("hand_"+s).z-H("upper_arm_"+s).z,2))
        out[f]=row
    print("CLIP",c,out)
