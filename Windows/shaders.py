"""Generate Direct3D shader sources from the Swift Metal programs at build time."""
from pathlib import Path
import re

src = Path(__file__).resolve().parents[1] / "Sources" / "Caldas"
target = src.parents[1] / ".build" / "windows"
target.mkdir(parents=True, exist_ok=True)

def source(name):
    text = (src / (name + ".swift")).read_text(encoding="utf8").split('"""')[1]
    text = text.split("using namespace metal;")[1]
    for old, new in (("dfdx(", "ddx("), ("dfdy(", "ddy("), ("mix(", "lerp("), ("fract(", "frac("), ("powr(", "pow("),
                     ("discard_fragment()", "discard"), ("[[position]]", ": SV_Position")):
        text = text.replace(old, new)
    text = re.sub(r'float([234])\(([\d.]+)\)',r'((float\1)\2)',text)
    return re.sub(r'\b(line|in|sample|point|triangle|linear|centroid)\b', r'v_\1', text)

def grid(duck):
    code = source("DuckRenderer" if duck else "FinRenderer")
    kind = "Duck" if duck else "Frame"
    fields = """float3 normal:TEXCOORD0; float3 local:TEXCOORD1; float2 uv:TEXCOORD2;
                nointerpolation uint part:TEXCOORD3; float lid:TEXCOORD4;""" if duck else """
                float3 world:TEXCOORD0; float3 local:TEXCOORD1; float2 uv:TEXCOORD2;
                float action:TEXCOORD3; nointerpolation uint part:TEXCOORD4;"""
    code = re.sub(r'struct Sample \{.*?\};', 'cbuffer Data : register(b0) { '+kind+' f; };\n'
                  'struct Sample { float4 pos:SV_Position; '+fields+' };',code,flags=re.S)
    code = re.sub(r'vertex Sample \w+\(uint (\w+).*?\)',r'Sample vs(uint \1:SV_VertexID)',code.replace('[[buffer(0)]]',''))
    code = re.sub(r'fragment float4 \w+\(Sample v_in .*?\)',r'float4 ps(Sample v_in):SV_Target',code)
    code = re.sub(r'return \{(.*?)\};', r'{ Sample outputValue = {\1}; return outputValue; }', code,flags=re.S)
    code = code.replace('constant Duck &f', 'Duck f').replace('thread float3 &local','out float3 local')
    code = code.replace('in.clip','in.pos')
    return code

def kitten():
    code = source("Renderer")
    head = (src / 'Model.swift').read_text().split('enum Part:')[1].split('}')[0]
    parts = sum(len(line.split(',')) for line in head.splitlines() if 'case ' in line)
    tails = int(re.search(r'let tailCount = (\d+)',(src / 'Model.swift').read_text())[1])
    for key, value in [('tailIndex',parts),('tailIndex+4',parts+4),('boneCount',parts+tails)]:
        code = code.replace('\\('+key+')',str(value))
    code = re.sub(r'struct Output \{.*?\};', '''struct Output {
        float4 pos:SV_Position; float3 color:TEXCOORD0; float3 normal:TEXCOORD1;
        float3 local:TEXCOORD2; float material:TEXCOORD3; float4 detail:TEXCOORD4;
    };''',code,flags=re.S)
    code = re.sub(r'inline Output deform\(.*?\{',f'''
    cbuffer Uniforms : register(b0) {{ Settings u; row_major float4x4 bones[{parts+tails}]; }};
    StructuredBuffer<Vertex> model : register(t0);
    Output deform(uint id, Settings u, bool fur) {{''',code,flags=re.S)
    code = code.replace('Output o;', 'Output o=(Output)0;').replace('int k=id%7;', 'uint k=id%7u;')
    code = code.replace('constant Settings &u','Settings u')
    code = re.sub(r'vertex Output model\(.*?float3 eye\(','''Output skin(uint id:SV_VertexID) { return deform(id,u,false); }
    Output hair(uint id:SV_VertexID,uint batch:SV_InstanceID) {
        uint count,stride;
        model.GetDimensions(count,stride);
        id+=batch*2048u*7u;
        if (id/7u>=count) {
            Output hidden=(Output)0;
            hidden.pos=float4(2,2,2,1);
            return hidden;
        }
        Output o=deform(id,u,true);
        o.material=1;
        return o;
    }
    float3 eye(''',code,flags=re.S)
    code = re.sub(r'fragment float4 shade\(.*?float2 q=\(p.xy', '''float4 shade(Output o):SV_Target { return illuminate(o,u); }
    float4 floorVertex(uint id:SV_VertexID):SV_Position {
        return float4(id==1 ? 3:-1,id==2 ? 3:-1,0.95,1);
    }
    Texture2D<float4> resolved : register(t1);
    SamplerState bilinear : register(s0);
    float4 coatFilter(float4 p:SV_Position):SV_Target {
        float2 pixel=1.0/u.state.zw;
        float2 uv=p.xy*pixel;
        float2 radius=clamp(0.00294*u.state.w/(2*u.camera.y),0.51,3.4)*pixel;
        float4 sum=resolved.SampleLevel(bilinear,uv,0)*0.22;
        [unroll] for(int i=0;i<6;++i) {
            float a=float(i)*1.04719755;
            sum+=resolved.SampleLevel(bilinear,uv+radius*float2(cos(a),sin(a)),0)*0.1;
            sum+=resolved.SampleLevel(bilinear,uv+radius*2.21*float2(cos(a+0.52),sin(a+0.52)),0)*0.03;
        }
        return sum;
    }
    float4 shadow(float4 p:SV_Position):SV_Target {
        float2 q=(p.xy''',code,flags=re.S)
    code = re.sub(r'Output (\w+)\s*=\s*\{\};',r'Output \1=(Output)0;',code)
    # Swift passes its matrix columns as consecutive vectors. HLSL indexes rows.
    code = code.replace('basis*float3x3(x,axis,z)','mul(float3x3(x,axis,z),basis)')
    code = code.replace('transpose(r)*view','mul(view,transpose(r))')
    code = code.replace('r*v.strand.xyz','mul(v.strand.xyz,r)').replace('r*t)','mul(t,r))')
    pat = re.compile(r'\b(root|head|r|m)\s*\*\s*((?:float[34]|normalize)?\()')
    while (match := pat.search(code)):
        level, j = 1, match.end()
        while level:
            level += (code[j]=='(')-(code[j]==')')
            j += 1
        code = code[:match.start()]+'mul('+code[match.start(2):j]+','+match[1]+')'+code[j:]
    return code

for name, program in [('Cat',kitten()),('Duck',grid(True)),('Fish',grid(False))]:
    (target / (name+'.hlsl')).write_text(program,encoding='utf8')
