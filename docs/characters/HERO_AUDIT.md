# Character audit: hero_high.glb

## Scene tree
hero_high (Node3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0)
  hero_rig (Node3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0)
    Skeleton3D (Skeleton3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0)
      hero_briefs (MeshInstance3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0) mesh=hero_high_hero_briefs (res://assets/characters/hero/hero_high.glb::ArrayMesh_h8rfs):<ArrayMesh#-9223372006857112072>
      hero (MeshInstance3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0) mesh=hero_high_hero_body (res://assets/characters/hero/hero_high.glb::ArrayMesh_bcgdb):<ArrayMesh#-9223372006806780419>
      hero_eyebrow005 (MeshInstance3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0) mesh=hero_high_eyebrow005 (res://assets/characters/hero/hero_high.glb::ArrayMesh_jwurs):<ArrayMesh#-9223372006773225985>
      hero_eyelashes01 (MeshInstance3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0) mesh=hero_high_eyelashes01 (res://assets/characters/hero/hero_high.glb::ArrayMesh_peeng):<ArrayMesh#-9223372006739671551>
      hero_high-poly (MeshInstance3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0) mesh=hero_high_high-poly (res://assets/characters/hero/hero_high.glb::ArrayMesh_e5al3):<ArrayMesh#-9223372006706117117>
      hero_short02 (MeshInstance3D) pos=(0.0, 0.0, 0.0) scale=(1.0, 1.0, 1.0) mesh=hero_high_short02 (res://assets/characters/hero/hero_high.glb::ArrayMesh_00vll):<ArrayMesh#-9223372006672562683>

## Mesh instances
- hero_briefs | visible=true | surfaces=1 | tris=4352 | AABB pos=(-0.204, 0.804, -0.102) size=(0.408, 0.171, 0.241) | skin=true | shapes=[]
- hero | visible=true | surfaces=1 | tris=24056 | AABB pos=(-0.578, 0.0, -0.099) size=(1.157, 1.779, 0.432) | skin=true | shapes=["Blink"]
- hero_eyebrow005 | visible=true | surfaces=1 | tris=192 | AABB pos=(-0.059, 1.676, 0.12) size=(0.118, 0.016, 0.03) | skin=true | shapes=[]
- hero_eyelashes01 | visible=true | surfaces=1 | tris=368 | AABB pos=(-0.052, 1.662, 0.13) size=(0.104, 0.017, 0.013) | skin=true | shapes=[]
- hero_high-poly | visible=true | surfaces=1 | tris=2040 | AABB pos=(-0.048, 1.655, 0.114) size=(0.096, 0.034, 0.026) | skin=true | shapes=[]
- hero_short02 | visible=true | surfaces=1 | tris=3344 | AABB pos=(-0.098, 1.584, -0.05) size=(0.189, 0.206, 0.219) | skin=true | shapes=[]

Total triangles: 34352 in 6 mesh instances

## Skin check
Skeleton: Skeleton3D, 53 bones
Bones: Root, pelvis, spine_01, spine_02, spine_03, clavicle_l, upperarm_l, lowerarm_l, hand_l, index_01_l, index_02_l, index_03_l, middle_01_l, middle_02_l, middle_03_l, pinky_01_l, pinky_02_l, pinky_03_l, ring_01_l, ring_02_l, ring_03_l, thumb_01_l, thumb_02_l, thumb_03_l, clavicle_r, upperarm_r, lowerarm_r, hand_r, index_01_r, index_02_r, index_03_r, middle_01_r, middle_02_r, middle_03_r, pinky_01_r, pinky_02_r, pinky_03_r, ring_01_r, ring_02_r, ring_03_r, thumb_01_r, thumb_02_r, thumb_03_r, neck_01, head, thigh_l, calf_l, foot_l, ball_l, thigh_r, calf_r, foot_r, ball_r

## Rest against posed AABB
Rest skinned AABB size: (1.157, 1.79, 0.435)
Posed skinned AABB size: (0.456, 1.203, 0.563)
Posed / rest diagonal ratio: 0.65 (limit 2.00)
RESULT: PASS
