extends Node3D

var pavers=preload("res://world/red_sandstone_pavement_diff_1k.jpg")
var paver_n=preload("res://world/red_sandstone_pavement_nor_gl_1k.jpg")
var blocks=preload("res://world/sandstone_blocks_04_diff_1k.jpg")
var block_n=preload("res://world/sandstone_blocks_04_nor_gl_1k.jpg")
var stone
var dark
var blue
var gilding
var rust
var steps
var water
var letters=[]
var sun=DirectionalLight3D.new()
var environment=Environment.new()
var rng=RandomNumberGenerator.new()
var foliage_mat=StandardMaterial3D.new()
var hours=["Late sun","Daylight","Dusk"]
var period=0

func surface(color,texture=null,normal=null,scale_uv=.3):
    var mat=StandardMaterial3D.new()
    mat.albedo_color=Color(color)
    mat.roughness=.84
    if texture:
        mat.albedo_texture=texture
        mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
        mat.normal_enabled=true
        mat.normal_texture=normal
        mat.normal_scale=.86
        mat.uv1_triplanar=true
        mat.uv1_world_triplanar=true
        mat.uv1_scale=Vector3.ONE*scale_uv
    return mat

func place(mesh,pos,material):
    var ob=MeshInstance3D.new()
    ob.mesh=mesh
    ob.material_override=material
    ob.position=pos
    add_child(ob)
    return ob

func block(pos,size,material,solid=false):
    var geom=BoxMesh.new()
    geom.size=size
    var obj=place(geom,pos,material)
    if solid: barrier(pos,size,pos.y>0.)
    return obj

func roundel(pos,r1,r2,h,material):
    var geom=CylinderMesh.new()
    geom.top_radius=r2
    geom.bottom_radius=r1
    geom.height=h
    geom.radial_segments=30
    return place(geom,pos,material)

func barrier(pos,size,cover=false):
    var b=StaticBody3D.new()
    var shape=CollisionShape3D.new()
    shape.shape=BoxShape3D.new()
    shape.shape.size=size
    b.position=pos
    b.add_child(shape)
    add_child(b)
    if cover:b.add_to_group("cover")

func pillar(p):
    roundel(p+Vector3.UP*.145,.887,.79,.29,dark)
    roundel(p+Vector3.UP*.35,.748,.731,.14,stone)
    roundel(p+Vector3.UP*2.833,.624,.508,5.,stone)
    for band in [[.52,.654,.16,blue],[.684,.65,.052,gilding],[.82,.638,.08,rust],[4.48,.552,.082,rust],[4.62,.54,.13,blue],[4.72,.537,.063,gilding]]:
        roundel(p+Vector3.UP*band[0],band[1],band[1],band[2],band[3])
    roundel(p+Vector3.UP*5.14,.523,.895,.76,dark)
    roundel(p+Vector3.UP*5.55,.926,.926,.13,blue)
    roundel(p+Vector3.UP*5.67,.964,.956,.098,gilding)
    block(p+Vector3.UP*5.84,Vector3(1.78,.28,1.78),stone)
    barrier(p+Vector3.UP*3.,Vector3(1.42,6.,1.42),true)

func sail(p,angle):
    var mat=surface("edd4a3")
    mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    var mesh=ImmediateMesh.new()
    mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
    for k in range(13):
        for a in [Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(0,1),Vector2(1,0),Vector2(1,1)]:
            var t=(k+a.x)/13.
            mesh.surface_set_normal(Vector3(.44,0.,1.).normalized())
            mesh.surface_add_vertex(Vector3(4.6*t,1.+a.y*(6.7-6.69*t),sin(PI*t)*(.46+.28*a.y)))
    mesh.surface_end()
    var boat=place(mesh,p,mat)
    boat.rotation.y=angle
    roundel(p+Vector3.UP*3.9,.063,.037,7.83,dark)
    var hull=roundel(p,.89,1.3,1.34,rust)
    hull.scale.x=3.76
    hull.rotation.y=angle

func light_setup(cam):
    var sky=Sky.new()
    var pan=PanoramaSkyMaterial.new()
    pan.panorama=preload("res://world/kloofendal_48d_partly_cloudy_puresky_2k.hdr")
    sky.sky_material=pan
    environment.sky=sky
    environment.background_mode=Environment.BG_SKY
    environment.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
    environment.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
    environment.ambient_light_sky_contribution=.235
    environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC
    environment.tonemap_white=5.8
    environment.tonemap_exposure=.93
    environment.fog_enabled=true
    environment.fog_sky_affect=.35
    environment.fog_density=.0068
    environment.fog_height_density=.068
    environment.fog_sun_scatter=.13
    if RenderingServer.get_current_rendering_method()=="forward_plus":
        environment.ssao_enabled=true
        environment.ssao_radius=.71
        environment.ssao_intensity=1.94
        environment.ssao_power=1.6
        environment.ssao_light_affect=.29
        environment.glow_enabled=true
        environment.glow_strength=.84
        environment.glow_intensity=.216
        environment.glow_hdr_threshold=1.41
        environment.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
    cam.environment=environment
    sun.shadow_enabled=true
    sun.shadow_bias=.03
    sun.shadow_normal_bias=.72
    sun.directional_shadow_max_distance=37.
    sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
    sun.directional_shadow_blend_splits=true
    sun.shadow_blur=1.93
    add_child(sun)
    set_time(0)

func set_time(index):
    period=index
    sun.rotation_degrees=[Vector3(-26,-104,0),Vector3(-49,-18,0),Vector3(-12,119,0)][period]
    sun.light_color=Color(["ffdaae","fff2dd","f98b44"][period])
    sun.light_energy=[2.4,1.83,1.69][period]
    environment.background_energy_multiplier=[.48,.69,.195][period]
    environment.ambient_light_energy=[.69,.71,.53][period]
    environment.ambient_light_color=Color(["afc1db","e6edff","8b9ede"][period])
    environment.fog_light_color=Color(["fed498","e3e1d2","d28f74"][period])

func create(cam):
    rng.seed=879
    light_setup(cam)
    stone=surface("fff2df",blocks,block_n,.225)
    dark=surface("bc915e",blocks,block_n,.27)
    blue=surface("368895",blocks,block_n,.37)
    rust=surface("b66245",blocks,block_n,.52)
    gilding=surface("dc9f51")
    gilding.metallic=.66
    gilding.roughness=.41
    steps=surface("fff1de",pavers,paver_n,.217)
    block(Vector3(0,-.65,0),Vector3(36,1.3,48),steps,true)
    for s in [-1,1]:
        for k in range(8):
            pillar(Vector3(6.*s,0.,k*5.8-20.3))
        block(Vector3(6.*s,6.24,0),Vector3(1.62,.53,43.),stone)
        block(Vector3(6.*s,6.53,0),Vector3(1.72,.085,43.1),dark)
        for x in [6.,10.85]:
            for z in [-24.,24.]:pillar(Vector3(x*s,0,z))
        for z in [-25.,25.]:
            block(Vector3(s*7.,2.15,z),Vector3(14.1,4.3,1.95),stone,true)
        for z in [-23.55,23.55]:
            block(Vector3(s*8.4,.36,z),Vector3(16.8,.72,.8),dark,true)
    block(Vector3(-16.,3.6,0.),Vector3(3.,7.2,48),stone,true)
    for k in 8:
        block(Vector3(-14.53,1.98,-19.8+k*5.65),Vector3(.26,4.,2.5),dark)
    block(Vector3(16.87,.37,0),Vector3(.67,.74,48.),dark,true)
    barrier(Vector3(17.,2.,0),Vector3(.34,4.,49.))
    for s in [-1,1]:barrier(Vector3(0,2.,24.*s),Vector3(40,4.,.25))
    var plane=PlaneMesh.new()
    plane.size=Vector2(310,530)
    water=ShaderMaterial.new()
    water.shader=preload("res://world/nile.gdshader")
    place(plane,Vector3(160,-.96,0),water)
    for i in 5:sail(Vector3(rng.randf_range(42.,82.),-.89,-110.+i*41.),rng.randf_range(.65,2.2))
    for i in 85:
        var loc=Vector3(rng.randf_range(-56,46),0,[-1.,1.][i%2]*rng.randf_range(34,84))
        var size=Vector3(rng.randf_range(5.,12.),rng.randf_range(3.,13.),rng.randf_range(5.,11.))
        block(loc+Vector3.UP*(size.y*.5-1.),size,stone)
        block(loc+Vector3.UP*(size.y-1.),size*Vector3(1.04,.044,1.05),dark)
    for i in 120:
        var a=i*2.4
        var p=Vector3(sin(a)*rng.randf_range(116,177),-3.,cos(a)*rng.randf_range(113,165))
        var r=rng.randf_range(9.,29.)
        roundel(p,1.46*r,r*.54,r*rng.randf_range(.7,2.8),dark)
func banner(p,side):
    var sheet=PlaneMesh.new()
    sheet.orientation=PlaneMesh.FACE_Z
    sheet.size=Vector2(1.62,3.92)
    sheet.subdivide_width=28
    sheet.subdivide_depth=28
    var cloth=ShaderMaterial.new()
    cloth.shader=preload("res://world/weave.gdshader")
    cloth.set_shader_parameter("stripe",Color("14516a") if side>0 else Color("8c381d"))
    cloth.set_shader_parameter("relief",block_n)
    var flag=place(sheet,p,cloth)
    flag.rotation.y=side*PI*.5
    block(p+Vector3.UP*1.97,Vector3(.116,.124,2.03),dark)

func frond(tool,a,u,v,curl,r):
    var w=Vector3(cos(a),0,sin(a))
    var p=Vector3(.2,5.,.33)+w*u*r+Vector3(-w.z,0,w.x)*v
    p.y+=u*2.5-curl*u*u-absf(v)*.85
    tool.set_normal((Vector3.UP+w*(curl*u*1.55-1.2)).normalized())
    tool.add_vertex(p)

func palm_mesh():
    var tool=SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    for k in 23:
        var a=2.4*k
        var curl=.95+k*.18
        var r=rng.randf_range(2.2,3.4)
        for j in range(27):
            for side in [-1.,1.]:
                var u=.037+j*.0335
                var v=side*rng.randf_range(.22,.46)*pow(sin(u*PI),.58)
                var du=rng.randf_range(.07,.159)
                tool.set_color(Color(["486432","495733","698349","867143","405f2d"][k%5]))
                for d in [Vector2(.0,.0),Vector2(.046,.0),Vector2(du,v),Vector2(.0,.0),Vector2(du,v),Vector2(du*.48,v*.79)]:
                    frond(tool,a,u+d.x,d.y,curl,r)
    for i in 28:
        for j in 10:
            tool.set_color(Color(["87552e","553829","684631"][i%3]))
            for d in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(1,0)]:
                var a=(j+d.x)*.6283185
                var t=(i+d.y)/28.
                var normal=Vector3(cos(a),.12,sin(a))
                tool.set_normal(normal.normalized())
                tool.add_vertex(Vector3(.2*t,5.*t-.07,.33*t*t)+Vector3(normal.x,0.,normal.z)*(.203-.079*t+.038*d.y))
    return tool.commit()

func urn(at,s):
    var pot=Node3D.new()
    add_child(pot)
    pot.position=at
    pot.scale=Vector3.ONE*s
    # An urn can occupy the landing spot beside a desk or column.
    var obstacle=StaticBody3D.new()
    var collision=CollisionShape3D.new()
    collision.shape=CylinderShape3D.new()
    collision.shape.radius=.25*s
    collision.shape.height=.92*s
    obstacle.position=at+Vector3.UP*.46*s
    obstacle.add_child(collision)
    add_child(obstacle)
    for row in [[.0,.119,.22,.21],[.21,.22,.267,.29],[.5,.267,.22,.14],[.64,.22,.118,.115],[.755,.118,.118,.086],[.841,.139,.139,.035]]:
        var shape=CylinderMesh.new()
        shape.bottom_radius=row[1]
        shape.top_radius=row[2]
        shape.height=row[3]
        shape.radial_segments=20
        var piece=place(shape,Vector3(0,row[0]+row[3]*.5,0),dark if row[0]>.69 else rust)
        piece.reparent(pot,false)

func furnish(points):
    foliage_mat.vertex_color_use_as_albedo=true
    foliage_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
    foliage_mat.roughness=.86
    var palms=palm_mesh()
    for s in [-1,1]:
        for i in 7:
            banner(Vector3(s*5.78,4.,-17.4+i*5.8),-s)
        for i in 6:
            var origin=Vector3(15.91,0.,s*(2.+i*3.83))
            var obj=place(palms,origin,foliage_mat)
            obj.scale=Vector3.ONE*rng.randf_range(.93,1.49)
            obj.rotation.y=rng.randf_range(-PI,PI)
            roundel(origin+Vector3.UP*.36,.61,.712,.72,dark)
            barrier(origin+Vector3.UP*2.4,Vector3(1.05,4.8,1.05))
        for i in range(13):
            var palm=place(palms,Vector3(rng.randf_range(-12.,22.),0.,s*rng.randf_range(26.,35.)),foliage_mat)
            palm.scale=Vector3.ONE*rng.randf_range(1.36,2.4)
        for i in 6:
            urn(Vector3(s*6.81,0,-19.38+i*5.81),rng.randf_range(.65,1.33))
    for center in points:
        var mat=surface("602615")
        block(center+Vector3.UP*.93,Vector3(2.22,.14,1.05),dark)
        for x in [-.84,.84]:
            block(center+Vector3(x,.48,0),Vector3(.265,.96,.91),stone)
        barrier(center+Vector3.UP*.54,Vector3(2.22,1.08,1.05),true)
        block(center+Vector3.UP*1.014,Vector3(1.02,.032,.88),blue)
        for i in 6:
            var log=roundel(center+Vector3(-.36+i*.15,1.096,0),.069,.069,.62,stone)
            log.rotation.x=PI*.5
        var letter=roundel(center+Vector3.UP*1.24,.088,.088,.799,gilding)
        letter.rotation.z=PI*.5
        letter.visible=letters.size()==0
        letters.append(letter)
        for x in [-.863,.863]:
            roundel(center+Vector3(x,1.42,0),.038,.061,.93,mat)
            roundel(center+Vector3(x,1.904,0),.082,.247,.24,gilding)
            var lamp=OmniLight3D.new()
            lamp.light_color=Color("ff9937")
            lamp.position=center+Vector3(x,2.14,0)
            lamp.omni_range=3.55
            lamp.light_energy=2.34
            add_child(lamp)
        urn(center+Vector3(-1.4,0,.02),1.23)
