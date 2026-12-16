#pragma once
#include "arc.hpp"
#include <vector>
#include <algorithm>
#include <stdexcept>

namespace arc {
struct Pixel { float r=0,g=0,b=0,a=0; };
using Image=std::vector<Pixel>;
struct Look {float hue=196, glow=1, shock=1;};
inline Pixel operator+(Pixel x,Pixel y){
    return {x.r+y.r,x.g+y.g,x.b+y.b,x.a+y.a};
}
inline Pixel operator*(Pixel x,float s){return {x.r*s,x.g*s,x.b*s,x.a*s};}

namespace detail {
struct Box { int l,t,r,b; };
inline Pixel tint(float hue){
    auto channel=[&](float shift){
        float f=std::abs(std::fmod(hue/60+shift,6.f)-3);
        return .035f+.965f*std::clamp(f-1,0.f,1.f);
    };
    return {channel(0),channel(4),channel(2),1};
}
// Finite three-tap filter. Both buffers start at zero outside the active box.
// The box only grows, so swap never exposes stale nonzero pixels.
inline size_t bloom(Image& field,int w,int h,Box b,int limit){
    Image scratch(field.size());
    size_t work=0;
    for(int d=1;d<=limit;d*=2){
        for(int axis=0;axis<2;axis++){
            int dx=axis?0:d,dy=axis?d:0,offset=dy*w+dx;
            b={std::max(0,b.l-dx),std::max(0,b.t-dy),
               std::min(w,b.r+dx),std::min(h,b.b+dy)};
            work+=size_t(b.r-b.l)*(b.b-b.t);
            for(int y=b.t;y<b.b;y++)for(int x=b.l;x<b.r;x++){
                int i=y*w+x;
                Pixel p=field[i]*.5f;
                if(x>=dx && y>=dy)p=p+field[i-offset]*.25f;
                if(x+dx<w && y+dy<h)p=p+field[i+offset]*.25f;
                scratch[i]=p;
            }
            field.swap(scratch);
        }
    }
    return work;
}
inline void warp(Image& out,int w,int h,float x,float y,float scale,float age,float shock){
    if(shock==0)return;
    const Image src=out;
    float radius=(30+440*age)*scale, width=15*scale;
    float amp=26*scale*shock*(1-age)*(1-age);
    int extent=int(radius+3*width)+1;
    for(int j=std::max(0,int(y)-extent);j<std::min(h,int(y)+extent+1);j++)
    for(int i=std::max(0,int(x)-extent);i<std::min(w,int(x)+extent+1);i++){
        float dx=i-x,dy=j-y,r=root(dx*dx+dy*dy),u=(r-radius)/width;
        if(r==0 || std::abs(u)>3)continue;
        float k=amp*u*std::exp(-u*u)/r;
        float sx=std::clamp(i+k*dx,0.f,float(w-1));
        float sy=std::clamp(j+k*dy,0.f,float(h-1));
        int left=int(sx),right=std::min(w-1,left+1),top=int(sy),bottom=std::min(h-1,top+1);
        auto row=[&](int line){
            return src[line*w+left]*(1-(sx-left))+src[line*w+right]*(sx-left);
        };
        out[j*w+i]=row(top)*(1-(sy-top))+row(bottom)*(sy-top);
    }
}
} // detail

// Design space is fitted and centered. Input and output use premultiplied RGBA.
inline Image render(int w,int h,float seconds,Params p={},Look look={},Image bg={}){
    auto valid=[](float x,float high){return x>=0 && x<=high;};
    if(w<1||h<1||w>16384||h>16384||!valid(seconds,6)||!valid(p.x,1200)||
       !valid(p.u,1200)||!valid(p.y,675)||!valid(p.v,675)||!valid(p.count,650)||
       !valid(p.sweep+1,2)||!valid(p.bend+420,840)||!valid(p.ribbon,2)||
       !valid(p.spread,5)||!valid(p.gravity+1600,3200)||!valid(p.swirl+1200,2400)||!valid(p.core-60,240)||!valid(p.trail-.25f,2.75f)||
       !valid(p.curl,600)||!valid(p.cell-80,240)||(p.stream!=0&&p.stream!=1)||
       !valid(p.weave,260)||!valid(p.speed,1800)||
       !valid(p.power,2)||!valid(p.jitter,3)||!valid(p.burst,2)||!valid(look.hue,360)||
       !valid(look.glow,2)||!valid(look.shock,2)||(!bg.empty()&&bg.size()!=size_t(w*h)))
        throw std::invalid_argument("invalid beam frame");
    if(bg.empty())bg.resize(w*h);
    Image light(w*h);
    float s=std::min(w/1200.f,h/675.f), ox=(w-1200*s)/2,oy=(h-675*s)/2;
    detail::Box box{w,h,0,0};
    Pixel colors[]={{.8f,.95f,1,1},detail::tint(look.hue+39),detail::tint(look.hue),
                    detail::tint(look.hue+194)};
    sample(seconds,p,[&](Stroke a){
        float x=ox+s*a.x,y=oy+s*a.y,dx=s*(a.u-a.x),dy=s*(a.v-a.y);
        float r=.5f*a.width*s, inv=1/(dx*dx+dy*dy+1e-9f);
        int l=std::max(0,int(std::min(x,x+dx)-r-1)),t=std::max(0,int(std::min(y,y+dy)-r-1));
        int right=std::min(w,int(std::max(x,x+dx)+r+2)),bottom=std::min(h,int(std::max(y,y+dy)+r+2));
        if(l>=right||t>=bottom)return;
        box={std::min(box.l,l),std::min(box.t,t),std::max(box.r,right),std::max(box.b,bottom)};
        for(int j=t;j<bottom;j++)for(int i=l;i<right;i++){
            float f=std::clamp(((i-x)*dx+(j-y)*dy)*inv,0.f,1.f);
            float u=i-x-f*dx,v=j-y-f*dy;
            float coverage=std::clamp(r+.5f-root(u*u+v*v),0.f,std::min(1.f,2*r));
            auto& dst=light[j*w+i];
            dst=dst+colors[int(a.layer)]*(coverage*a.alpha*(a.layer==0?10:4));
        }
    });
    Image halo;
    if(look.glow>0 && (box.l<box.r || p.sweep>=0)){
        halo=light;
        if(box.l<box.r)detail::bloom(halo,w,h,box,std::max(1,int(32*s)));
    }
    auto blue=detail::tint(look.hue+13);
    bool moving=p.sweep>=0;
    float age=moving?phase(seconds):seconds-std::floor(seconds);
    Point tip=path(p,head(age,p.sweep));
    float event=moving?clamp01(age-p.sweep):age;
    for(int i=0;i<w*h;i++){
        Pixel e=light[i];
        if(!halo.empty()){
            Pixel q=halo[i];
            Pixel colored{q.r*blue.r,q.g*blue.g,q.b*blue.b,q.a};
            e=e+(colored*.52f+q*.04f)*look.glow;
            auto flare=[&](float x,float y){
                float dx=(i%w-ox)/s-x,dy=(i/w-oy)/s-y;
                float r2=dx*dx+dy*dy;
                float spot=1/(1+r2*.002f), ray=1/(1+dx*dx*.0001f+dy*dy*.45f);
                float fade=std::max(0.f,1-r2/160000.f);
                float strength=look.glow*p.power*(1+p.burst/(1+age*12))*fade;
                e=e+blue*((spot*spot*16+ray*1.6f)*strength);
            };
            if(moving){
                float pulse=clamp01(1-event*4);
                if(!p.stream && pulse>0){
                    float dx=(i%w-ox)/s-tip.x,dy=(i/w-oy)/s-tip.y;
                    float core=1/(1+.004f*(dx*dx+dy*dy));
                    e=e+blue*(core*core*32*pulse*look.glow*p.power);
                }
            }else{
                flare(p.x,p.y);
                flare(p.u,p.v);
            }
        }
        auto map=[](float x){return x/(1+x);};
        Pixel layer{map(e.r),map(e.g),map(e.b),map(e.a)};
        bg[i]=layer+bg[i]*(1-layer.a);
    }
    if(!p.stream && age>=p.sweep && event<1)detail::warp(bg,w,h,ox+p.u*s,oy+p.v*s,s,event,look.shock);
    return bg;
}
} // arc
