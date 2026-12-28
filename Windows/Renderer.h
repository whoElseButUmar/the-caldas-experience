#pragma once
#include "Overlay.h"

namespace pets {
using API = int (*)(int,int,int,void*);
inline API engine = nullptr;
enum { Mesh, Grid, Advance, Pose, Label, Choose, Effect, Audio, Cancel, Memory };
inline std::vector<BYTE> read(int op,int i,int j=0) {
    int bytes=engine(op,i,j,nullptr);
    check(bytes>0 && bytes<=64*1024*1024);
    std::vector<BYTE> result(bytes);
    check(engine(op,i,j,result.data())==bytes);
    return result;
}

struct Target {
    ComPtr<ID3D11Texture2D> color, depth, resolve, staging;
    ComPtr<ID3D11RenderTargetView> view, finalView;
    ComPtr<ID3D11ShaderResourceView> resolved;
    ComPtr<ID3D11Texture2D> filtered;
    ComPtr<ID3D11DepthStencilView> z;
    UINT width=0,height=0;
    void prepare(ID3D11Device* dev,UINT w,UINT h,UINT samples,bool cat) {
        if (width==w && height==h) return;
        *this=Target{};
        D3D11_TEXTURE2D_DESC desc{};
        desc.Width=w; desc.Height=h; desc.MipLevels=desc.ArraySize=1;
        desc.Format=DXGI_FORMAT_B8G8R8A8_UNORM;
        desc.SampleDesc.Count=samples;
        desc.BindFlags=D3D11_BIND_RENDER_TARGET;
        if (cat && samples==1) desc.BindFlags|=D3D11_BIND_SHADER_RESOURCE;
        check(SUCCEEDED(dev->CreateTexture2D(&desc,nullptr,&color)));
        check(SUCCEEDED(dev->CreateRenderTargetView(color.Get(),nullptr,&view)));
        desc.BindFlags=D3D11_BIND_DEPTH_STENCIL;
        desc.Format=DXGI_FORMAT_D32_FLOAT;
        check(SUCCEEDED(dev->CreateTexture2D(&desc,nullptr,&depth)));
        check(SUCCEEDED(dev->CreateDepthStencilView(depth.Get(),nullptr,&z)));
        desc.Format=DXGI_FORMAT_B8G8R8A8_UNORM;
        desc.BindFlags=cat ? D3D11_BIND_SHADER_RESOURCE : 0;
        desc.SampleDesc.Count=1;
        if (samples>1) check(SUCCEEDED(dev->CreateTexture2D(&desc,nullptr,&resolve)));
        if (cat) {
            check(SUCCEEDED(dev->CreateShaderResourceView(samples>1 ? resolve.Get() : color.Get(),nullptr,&resolved)));
            desc.BindFlags=D3D11_BIND_RENDER_TARGET;
            check(SUCCEEDED(dev->CreateTexture2D(&desc,nullptr,&filtered)));
            check(SUCCEEDED(dev->CreateRenderTargetView(filtered.Get(),nullptr,&finalView)));
        }
        desc.BindFlags=0;
        desc.Usage=D3D11_USAGE_STAGING;
        desc.CPUAccessFlags=D3D11_CPU_ACCESS_READ;
        check(SUCCEEDED(dev->CreateTexture2D(&desc,nullptr,&staging)));
        width=w; height=h;
    }
    void transfer(ID3D11DeviceContext* ctx,Overlay& panel) {
        panel.resize(int(width),int(height));
        D3D11_MAPPED_SUBRESOURCE map{};
        check(SUCCEEDED(ctx->Map(staging.Get(),0,D3D11_MAP_READ,0,&map)));
        for (UINT row=0;row<height;++row)
            memcpy(panel.pixels+row*width,static_cast<BYTE*>(map.pData)+row*map.RowPitch,width*4);
        ctx->Unmap(staging.Get(),0);
    }
};

struct Geometry {
    ComPtr<ID3D11Buffer> buffer;
    UINT count=0;
    void create(ID3D11Device* dev,const void* bytes,UINT size,UINT stride=0) {
        D3D11_BUFFER_DESC d{};
        d.ByteWidth=size;
        d.Usage=D3D11_USAGE_IMMUTABLE;
        d.BindFlags=stride ? D3D11_BIND_SHADER_RESOURCE : D3D11_BIND_INDEX_BUFFER;
        d.MiscFlags=stride ? D3D11_RESOURCE_MISC_BUFFER_STRUCTURED : 0;
        d.StructureByteStride=stride;
        D3D11_SUBRESOURCE_DATA data{bytes,0,0};
        check(SUCCEEDED(dev->CreateBuffer(&d,&data,&buffer)));
        count=size/(stride?stride:4);
    }
};

struct Renderer {
    ComPtr<ID3D11Device> dev;
    ComPtr<ID3D11DeviceContext> ctx;
    ComPtr<ID3D11VertexShader> skin,hair,floor,duck,fish;
    ComPtr<ID3D11PixelShader> shade,shadow,down,fins,filter;
    ComPtr<ID3D11Buffer> params;
    ComPtr<ID3D11ShaderResourceView> model[2];
    Geometry mesh[3], ribbons[4], grids[2][4];
    Target targets[4];
    UINT samples=1;
    bool software=false;
    template<class T> void shader(int id,ComPtr<T>& out) {
        auto r=FindResourceW(nullptr,MAKEINTRESOURCEW(id),RT_RCDATA);
        check(r!=nullptr);
        auto p=LockResource(LoadResource(nullptr,r));
        auto n=SizeofResource(nullptr,r);
        if constexpr (std::is_same_v<T,ID3D11VertexShader>) {
            check(SUCCEEDED(dev->CreateVertexShader(p,n,nullptr,&out)));
        } else check(SUCCEEDED(dev->CreatePixelShader(p,n,nullptr,&out)));
    }
    void start() {
        auto make=[&](D3D_DRIVER_TYPE driver) {
            const D3D_FEATURE_LEVEL level=D3D_FEATURE_LEVEL_11_0;
            return D3D11CreateDevice(nullptr,driver,nullptr,D3D11_CREATE_DEVICE_BGRA_SUPPORT,&level,1,
                D3D11_SDK_VERSION,&dev,nullptr,&ctx);
        };
        if (FAILED(make(D3D_DRIVER_TYPE_HARDWARE))) {
            check(SUCCEEDED(make(D3D_DRIVER_TYPE_WARP)));
            software=true;
        }
        for (UINT n:{4u,2u}) {
            UINT a=0,b=0;
            dev->CheckMultisampleQualityLevels(DXGI_FORMAT_B8G8R8A8_UNORM,n,&a);
            dev->CheckMultisampleQualityLevels(DXGI_FORMAT_D32_FLOAT,n,&b);
            if (a && b && (!software || n==2)) { samples=n; break; }
        }
        shader(100,skin); shader(101,hair); shader(102,shade);
        shader(103,floor); shader(104,shadow);
        shader(105,duck); shader(106,down); shader(107,fish); shader(108,fins);
        shader(109,filter);
        D3D11_SAMPLER_DESC sampling{};
        sampling.Filter=D3D11_FILTER_MIN_MAG_LINEAR_MIP_POINT;
        sampling.AddressU=sampling.AddressV=sampling.AddressW=D3D11_TEXTURE_ADDRESS_CLAMP;
        sampling.ComparisonFunc=D3D11_COMPARISON_NEVER;
        sampling.MaxAnisotropy=1;
        ComPtr<ID3D11SamplerState> sampler;
        check(SUCCEEDED(dev->CreateSamplerState(&sampling,&sampler)));
        ctx->PSSetSamplers(0,1,sampler.GetAddressOf());
        D3D11_RASTERIZER_DESC raster{};
        raster.FillMode=D3D11_FILL_SOLID;
        raster.CullMode=D3D11_CULL_NONE;
        raster.DepthClipEnable=TRUE;
        raster.MultisampleEnable=samples>1;
        ComPtr<ID3D11RasterizerState> rs;
        check(SUCCEEDED(dev->CreateRasterizerState(&raster,&rs)));
        ctx->RSSetState(rs.Get());
        D3D11_BLEND_DESC blend{};
        auto& b=blend.RenderTarget[0];
        b.BlendEnable=TRUE;
        b.SrcBlend=b.SrcBlendAlpha=D3D11_BLEND_ONE;
        b.DestBlend=b.DestBlendAlpha=D3D11_BLEND_INV_SRC_ALPHA;
        b.BlendOp=b.BlendOpAlpha=D3D11_BLEND_OP_ADD;
        b.RenderTargetWriteMask=D3D11_COLOR_WRITE_ENABLE_ALL;
        ComPtr<ID3D11BlendState> bs;
        check(SUCCEEDED(dev->CreateBlendState(&blend,&bs)));
        ctx->OMSetBlendState(bs.Get(),nullptr,0xffffffff);
        D3D11_DEPTH_STENCIL_DESC depth{};
        depth.DepthEnable=TRUE;
        depth.DepthWriteMask=D3D11_DEPTH_WRITE_MASK_ALL;
        depth.DepthFunc=D3D11_COMPARISON_LESS_EQUAL;
        ComPtr<ID3D11DepthStencilState> ds;
        check(SUCCEEDED(dev->CreateDepthStencilState(&depth,&ds)));
        ctx->OMSetDepthStencilState(ds.Get(),0);
        D3D11_BUFFER_DESC data{};
        data.BindFlags=D3D11_BIND_CONSTANT_BUFFER;
        data.ByteWidth=4096;
        check(SUCCEEDED(dev->CreateBuffer(&data,nullptr,&params)));
        ctx->VSSetConstantBuffers(0,1,params.GetAddressOf());
        ctx->PSSetConstantBuffers(0,1,params.GetAddressOf());
        ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    }
    void loadCats() {
        if (mesh[0].buffer) return;
        for (int i=0;i<3;++i) {
            auto bytes=read(Mesh,i);
            mesh[i].create(dev.Get(),bytes.data(),UINT(bytes.size()),i==1 ? 0 : 64);
            if (i!=1) {
                D3D11_SHADER_RESOURCE_VIEW_DESC desc{};
                desc.ViewDimension=D3D11_SRV_DIMENSION_BUFFER;
                desc.Buffer.NumElements=mesh[i].count;
                check(SUCCEEDED(dev->CreateShaderResourceView(mesh[i].buffer.Get(),&desc,&model[i/2])));
            }
        }
        engine(Mesh,3,0,nullptr);
    }
    void coat(int tier) {
        // Repeat one index pattern per 2048 roots. The vertex shader clips
        // the unused end of the last batch before looking up a root.
        constexpr UINT batch=2048;
        auto& geo=ribbons[tier];
        if (!geo.buffer) {
            constexpr UINT rank[]={0,4,2,6,1,5,3,7};
            constexpr UINT keep[]={4,6,7,8};
            constexpr UINT path[]={0,1,2,2,1,3,2,3,4,4,3,5,4,5,6};
            std::vector<uint16_t> ids;
            for (UINT i=0;i<batch;++i) if (rank[i%8]<keep[tier]) {
                for (int j=0;j<(tier<2 ? 9 : 15);++j) ids.push_back(uint16_t(i*7+(tier<2 && j==8 ? 6 : path[j])));
            }
            geo.create(dev.Get(),ids.data(),UINT(ids.size()*2));
            geo.count=UINT(ids.size());
        }
        ctx->VSSetShaderResources(0,1,model[1].GetAddressOf());
        ctx->VSSetShader(hair.Get(),nullptr,0);
        ctx->PSSetShader(shade.Get(),nullptr,0);
        ctx->IASetIndexBuffer(geo.buffer.Get(),DXGI_FORMAT_R16_UINT,0);
        ctx->DrawIndexedInstanced(geo.count,(mesh[2].count+batch-1)/batch,0,0,0);
    }
    void draw(ID3D11VertexShader* vs,ID3D11PixelShader* ps,Geometry* geo) {
        ctx->VSSetShader(vs,nullptr,0);
        ctx->PSSetShader(ps,nullptr,0);
        if (!geo) { ctx->Draw(3,0); return; }
        ctx->IASetIndexBuffer(geo->buffer.Get(),DXGI_FORMAT_R32_UINT,0);
        ctx->DrawIndexed(geo->count,0,0);
    }
    void render(int i,UINT width,UINT height,bool joint) {
        auto& target=targets[i];
        target.prepare(dev.Get(),width,height,samples,i<2);
        ctx->OMSetRenderTargets(1,target.view.GetAddressOf(),target.z.Get());
        const FLOAT clear[4]{};
        ctx->ClearRenderTargetView(target.view.Get(),clear);
        ctx->ClearDepthStencilView(target.z.Get(),D3D11_CLEAR_DEPTH,1,0);
        D3D11_VIEWPORT viewport{0,0,float(width),float(height),0,1};
        ctx->RSSetViewports(1,&viewport);
        int tier=software ? 0 : i<2 ? (width<240 ? 0:width<380 ? 1:width<540 ? 2:3)
                                     : (width<185 ? 0:width<300 ? 1:width<405 ? 2:3);
        alignas(16) float constants[2][1024]{};
        for (int k=0;k<=(joint ? 1 : 0);++k) {
            constants[k][0]=float(width); constants[k][1]=float(height);
            int bytes=engine(Pose,i+k,tier,constants[k]);
            check(bytes>0 && bytes<=4096);
            ctx->UpdateSubresource(params.Get(),0,nullptr,constants[k],0,0);
            if (i<2) draw(floor.Get(),shadow.Get(),nullptr);
        }
        if (i<2) {
            loadCats();
            for (int k=0;k<=(joint ? 1 : 0);++k) {
                if (joint) ctx->UpdateSubresource(params.Get(),0,nullptr,constants[k],0,0);
                ctx->VSSetShaderResources(0,1,model[0].GetAddressOf());
                draw(skin.Get(),shade.Get(),&mesh[1]);
                coat(tier);
            }
        } else {
            auto& geo=grids[i-2][tier];
            if (!geo.buffer) {
                auto bytes=read(Grid,i,tier);
                geo.create(dev.Get(),bytes.data(),UINT(bytes.size()));
            }
            draw(i==2 ? duck.Get() : fish.Get(),i==2 ? down.Get() : fins.Get(),&geo);
        }
        ctx->OMSetRenderTargets(0,nullptr,nullptr);
        if (samples>1)
            ctx->ResolveSubresource(target.resolve.Get(),0,target.color.Get(),0,DXGI_FORMAT_B8G8R8A8_UNORM);
        auto result=samples>1 ? target.resolve.Get() : target.color.Get();
        if (i<2) {
            ctx->OMSetRenderTargets(1,target.finalView.GetAddressOf(),nullptr);
            ctx->ClearRenderTargetView(target.finalView.Get(),clear);
            ctx->PSSetShaderResources(1,1,target.resolved.GetAddressOf());
            draw(floor.Get(),filter.Get(),nullptr);
            ID3D11ShaderResourceView* empty=nullptr;
            ctx->PSSetShaderResources(1,1,&empty);
            ctx->OMSetRenderTargets(0,nullptr,nullptr);
            result=target.filtered.Get();
        }
        ctx->CopyResource(target.staging.Get(),result);
    }
};
} // namespace pets
