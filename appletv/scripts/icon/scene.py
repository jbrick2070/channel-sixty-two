"""The icon's 3D scene, run inside Blender by make.py: the number with its ring, or the marigold."""
import bpy, json, os, sys, math, random
from mathutils import Vector, Matrix
a=sys.argv[sys.argv.index('--')+1:]; what,W,H,samples,out=a[0],int(a[1]),int(a[2]),int(a[3]),a[4]
zoom=float(a[5]) if len(a)>5 else 1.0
RR,RT,RX,RY=[float(x) for x in (a[6].split(',') if len(a)>6 else '10.45,2.5,60.5,.5'.split(','))]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene; sc.render.engine='CYCLES'
p=bpy.context.preferences.addons['cycles'].preferences
for kind in ('OPTIX','CUDA'):
    try:
        p.compute_device_type=kind; p.get_devices(); [setattr(d,'use',d.type==kind) for d in p.devices]; sc.cycles.device='GPU'; break
    except Exception as e: print(e)
sc.cycles.samples=samples; sc.cycles.use_denoising=True; sc.render.film_transparent=True
sc.cycles.max_bounces=10; sc.cycles.transparent_max_bounces=12
sc.render.resolution_x,sc.render.resolution_y=W,H
sc.view_settings.view_transform='Standard'; sc.view_settings.look='None'
sc.render.image_settings.file_format='PNG'; sc.render.image_settings.color_mode='RGBA'; sc.render.image_settings.color_depth='16'
def mat(name,color,rough=.2,metal=0,coat=1.0,emit=0,spec=.5,coatrough=.03,sheen=0):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; i=b.inputs
    i['Base Color'].default_value=(*color,1); i['Roughness'].default_value=rough; i['Metallic'].default_value=metal
    i['Coat Weight'].default_value=coat; i['Coat Roughness'].default_value=coatrough; i['Specular IOR Level'].default_value=spec
    i['Emission Color'].default_value=(*color,1); i['Emission Strength'].default_value=emit
    return m
def lin(h): 
    c=[int(h[k:k+2],16)/255 for k in (1,3,5)]; return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c)
digits=bpy.data.objects.new('digits',None); sc.collection.objects.link(digits)
def shape(rings,depth,bevel,z,material,res=8):
    cu=bpy.data.curves.new('c','CURVE'); cu.dimensions='2D'; cu.fill_mode='BOTH'
    for r in rings:
        s=cu.splines.new('POLY'); pts=r['pts']; s.points.add(len(pts)-1)
        for q,(x,y) in zip(s.points,pts): q.co=((x-930)/100,(420-y)/100,0,1)
        s.use_cyclic_u=True
    cu.extrude=depth; cu.bevel_depth=bevel; cu.bevel_resolution=res; cu.offset=-bevel
    o=bpy.data.objects.new('g',cu); o.location.z=z; o.data.materials.append(material); o.parent=digits; sc.collection.objects.link(o); return o
def ramp_face():
    # warm yellow at the top, a little deeper at the bottom
    m=mat('face',lin('#FFE81A'),rough=.27,coat=.9,emit=.36); n=m.node_tree; b=n.nodes['Principled BSDF']
    t=n.nodes.new('ShaderNodeTexCoord'); x=n.nodes.new('ShaderNodeSeparateXYZ'); r=n.nodes.new('ShaderNodeValToRGB'); mp=n.nodes.new('ShaderNodeMapRange')
    mp.inputs['From Min'].default_value=-3.8; mp.inputs['From Max'].default_value=3.8
    r.color_ramp.elements[0].color=(*lin('#FFCE00'),1); r.color_ramp.elements[1].color=(*lin('#FFF23A'),1); r.color_ramp.elements[1].position=.75
    n.links.new(t.outputs['Object'],x.inputs[0]); n.links.new(x.outputs['Y'],mp.inputs[0]); n.links.new(mp.outputs[0],r.inputs[0])
    n.links.new(r.outputs[0],b.inputs['Base Color']); n.links.new(r.outputs[0],b.inputs['Emission Color']); return m
def ring_bars(R,tube):
    bpy.ops.mesh.primitive_torus_add(major_radius=R,minor_radius=tube,major_segments=360,minor_segments=40); o=bpy.context.object; bpy.ops.object.shade_smooth()
    m=mat('bars',(1,1,1),rough=.12,coat=1,emit=.35); n=m.node_tree; b=n.nodes['Principled BSDF']
    t=n.nodes.new('ShaderNodeTexCoord'); g=n.nodes.new('ShaderNodeTexGradient'); g.gradient_type='RADIAL'; r=n.nodes.new('ShaderNodeValToRGB')
    cols=['#FFE500','#17D9F2','#12D96B','#FF2FC0','#FF3B2F','#2F6BFF']; seq=cols*2; e=r.color_ramp.elements; soft=.004
    stops=[]
    for i,c in enumerate(seq):
        s=i/len(seq); stops+= [(s+soft,c),(s+1/len(seq)-soft,c)]
    while len(e)>1: e.remove(e[-1])
    e[0].position=stops[0][0]; e[0].color=(*lin(stops[0][1]),1)
    for pos,c in stops[1:]: q=e.new(pos); q.color=(*lin(c),1)
    n.links.new(t.outputs['Object'],g.inputs[0]); n.links.new(g.outputs[0],r.inputs[0]); n.links.new(r.outputs[0],b.inputs['Base Color']); n.links.new(r.outputs[0],b.inputs['Emission Color'])
    o.data.materials.clear(); o.data.materials.append(m); return o
def marigold(R=1.5):
    root=bpy.data.objects.new('marigold',None); sc.collection.objects.link(root); random.seed(62)
    mats=[mat(f'p{i}',lin(c),rough=.42,coat=.35,emit=.20,coatrough=.2) for i,c in enumerate(['#FF6A00','#FF7A00','#FF8A00','#FF9A00','#FFAB00','#FFBC14','#FFD040'])]
    layers=[(1.0,17,8),(.90,16,20),(.78,15,33),(.64,13,46),(.50,11,58),(.35,8,70),(.20,5,82)]
    for L,(rad,n,tilt) in enumerate(layers):
        for k in range(n):
            U,V=11,13; vs,fs=[],[]; ln=R*rad*.98; wd=2*math.pi*R*rad/n*1.02; ph=random.random()*6.28
            for v in range(V):
                t=v/(V-1); w=wd*(.30+.95*math.sin(min(1,t*1.12)*math.pi*.56)); 
                for u in range(U):
                    s=u/(U-1)*2-1; edge=max(0,t-.45)/.55
                    x=s*w/2; y=ln*(.10+.90*t)-(s*s)*ln*.13*edge+ln*.035*edge*math.cos(s*9+ph)
                    z=.10*R*math.sin(t*math.pi*.9)+.055*R*edge*math.sin(s*7+ph)+.10*R*(s*s)*edge-.10*R*t*t
                    vs.append((x,y,z))
            for v in range(V-1):
                for u in range(U-1): i=v*U+u; fs.append((i,i+1,i+U+1,i+U))
            me=bpy.data.meshes.new('p'); me.from_pydata(vs,[],fs); me.materials.append(mats[L]); o=bpy.data.objects.new('p',me); sc.collection.objects.link(o); o.parent=root
            for f in me.polygons: f.use_smooth=True
            so=o.modifiers.new('s','SOLIDIFY'); so.thickness=.035*R; sb=o.modifiers.new('b','SUBSURF'); sb.levels=sb.render_levels=2
            ang=2*math.pi*(k+.5*(L%2))/n+random.uniform(-.05,.05)
            o.matrix_local=Matrix.Rotation(ang,4,'Z')@Matrix.Translation((0,0,.09*R*L))@Matrix.Rotation(math.radians(tilt+random.uniform(-4,4)),4,'X')
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.16*R,location=(0,0,.62*R),segments=32,ring_count=16); c=bpy.context.object; c.data.materials.append(mats[5]); c.parent=root
    return root
body=mat('body',lin('#0A3FD8'),rough=.22,metal=.1,coat=1,emit=.34); face=ramp_face(); edge=mat('edge',lin('#19C8F5'),rough=.12,metal=.35,coat=1,emit=.12)
if what in('digits','all','ringonly'):
    G=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'shapes.json')))
    for k,v in G.items():
        small=k not in '62'
        shape(v['body'],.55,.10,-.55,body)
        shape(v['body'],.02,.055,.06,edge)
        shape(v['face'],.10,.085 if not small else .06,.16,face,10)
    if what=='ringonly': digits.hide_render=True
rim=bpy.data.objects.new('ring',None); sc.collection.objects.link(rim)
if what in('digits','all','ringonly'):
    r=ring_bars(RR,.23); r.parent=rim
    bpy.ops.mesh.primitive_torus_add(major_radius=RR,minor_radius=.05,major_segments=360,minor_segments=12); core=bpy.context.object
    core.data.materials.append(mat('core',(1,1,1),emit=1.6,coat=0)); core.parent=rim; core.location.z=.21; bpy.ops.object.shade_smooth()
    rim.matrix_world=Matrix.Rotation(math.radians(RT),4,'Z')@Matrix.Rotation(math.radians(-RX),4,'X')
    rim.location=(.1,RY,0)
digits.matrix_world=Matrix.Rotation(math.radians(-7),4,'X')@Matrix.Rotation(math.radians(-9),4,'Y')
if what in('marigold','all'):
    m=marigold(1.62); m.matrix_world=Matrix.Translation((9.72,3.02,.9))@Matrix.Rotation(math.radians(-14),4,'X')@Matrix.Rotation(math.radians(-16),4,'Y')
# light: a big soft box above, a cool one from the left, a warm magenta edge from below right
def area(loc,size,power,color,sy=None):
    l=bpy.data.lights.new('l','AREA'); l.energy=power; l.color=color; l.size=size
    if sy: l.shape='RECTANGLE'; l.size_y=sy
    o=bpy.data.objects.new('l',l); sc.collection.objects.link(o); o.location=loc; o.rotation_euler=(Vector((0,0,0))-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
area((-3,13,13),16,2600,(1,.98,.95),7); area((-19,3,4),11,1300,(.5,.8,1)); area((15,-12,-7),12,2600,(1,.25,.8)); area((0,-3,24),12,650,(1,1,1))
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.12,.10,.26,1); w.node_tree.nodes['Background'].inputs[1].default_value=.9
cam=bpy.data.cameras.new('c'); co=bpy.data.objects.new('c',cam); sc.collection.objects.link(co); sc.camera=co
cam.lens=70; cam.sensor_width=36; co.location=(.32,-.42,48/zoom)
sc.render.filepath=out; bpy.ops.render.render(write_still=True)
