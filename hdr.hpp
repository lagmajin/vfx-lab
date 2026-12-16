#pragma once
#include "arc.hpp"

namespace arc::hdr {
struct RGB {
    float r,g,b;
    RGB operator+(RGB q)const{return {r+q.r,g+q.g,b+q.b};}
    RGB operator*(float s)const{return {r*s,g*s,b*s};}
};
struct Style {float hue,shift,gain,glow;};
struct Timing {
    float start=0,stop=6,attack=0,release=0;
    float weight(float t)const{
        if(t<start||t>stop)return 0;
        auto smooth=[](float x){float a=clamp01(x);return a*a*(3-2*a);};
        return (attack>0?smooth((t-start)/attack):1)*
               (release>0?smooth((stop-t)/release):1);
    }
};
inline float maxf(float a,float b){return a>b?a:b;}
inline float minf(float a,float b){return a<b?a:b;}
inline RGB pigment(float hue){
    auto channel=[](float x){
        float u=x-6*int(x/6);
        float a=u>3?u-3:3-u;
        float v=clamp01(a-1);
        return .002f+.998f*v*v;
    };
    float h=hue/60+12;
    return {channel(h),channel(h+4),channel(h+2)};
}
inline RGB color(Stroke s,Style style){
    float age=clamp01(s.age);
    float t=age*age*(3-2*age);
    RGB rgb=pigment(style.hue+style.shift*t+(s.layer==1?32:0));
    float white=s.layer==0?.38f:.055f*(1-age)*(1-age);
    return rgb*(1-white)+RGB{1,1,1}*white;
}
inline float tone(float x){return x/(1+x);}
struct Surface {
    static constexpr int W=1200,H=675,S=4,B=W/S,D=(H+S-1)/S;
    RGB raw[W*H],small[B*D],tmp[B*D];
    float opacity[W*H];
    unsigned char pixels[W*H*4];
    void clear(){
        for(auto& a:opacity)a=0;
        for(auto& p:raw)p={};
        for(auto& p:small)p={};
    }
    void add(Stroke a,Style style){
        float dx=a.u-a.x,dy=a.v-a.y,r=a.width*.5f;
        float inv=1/(dx*dx+dy*dy+1e-9f);
        RGB light=color(a,style)*(a.alpha*style.gain*2.6f);
        int l=int(maxf(0,minf(a.x,a.u)-r-1)),right=int(minf(W,maxf(a.x,a.u)+r+2));
        int top=int(maxf(0,minf(a.y,a.v)-r-1)),bottom=int(minf(H,maxf(a.y,a.v)+r+2));
        for(int y=top;y<bottom;y++)for(int x=l;x<right;x++){
            float u=x-a.x,v=y-a.y,f=clamp01((u*dx+v*dy)*inv);
            u-=f*dx;v-=f*dy;
            float cov=minf(a.width,clamp01(r+.5f-root(u*u+v*v)));
            if(cov<=0)continue;
            int i=y*W+x,j=(y/S)*B+x/S;
            RGB e=light*cov;
            raw[i]=raw[i]+e;
            small[j]=small[j]+e*(style.glow/(S*S));
        }
    }
    void blur(int d){
        for(int y=0;y<D;y++)for(int x=0;x<B;x++){
            int i=y*B+x;
            RGB p=small[i]*.5f;
            if(x>=d)p=p+small[i-d]*.25f;
            if(x+d<B)p=p+small[i+d]*.25f;
            tmp[i]=p;
        }
        for(int y=0;y<D;y++)for(int x=0;x<B;x++){
            int i=y*B+x;
            RGB p=tmp[i]*.5f;
            if(y>=d)p=p+tmp[i-d*B]*.25f;
            if(y+d<D)p=p+tmp[i+d*B]*.25f;
            small[i]=p;
        }
    }
    template<class Write>
    void linear(Write write){
        for(int d=1;d<=4;d*=2){blur(d);blur(d);}
        for(int y=0;y<H;y++)for(int x=0;x<W;x++){
            int i=y*W+x;
            float u=maxf(0,(x-1.5f)/S),v=maxf(0,(y-1.5f)/S);
            int j=int(v)*B+int(u),ox=int(u)+1<B?1:0,oy=int(v)+1<D?B:0;
            float fx=u-int(u),fy=v-int(v);
            RGB halo=(small[j]*(1-fx)+small[j+ox]*fx)*(1-fy)
                    +(small[j+oy]*(1-fx)+small[j+oy+ox]*fx)*fy;
            write(i,raw[i]+halo*.32f,opacity[i]);
        }
    }
    void resolve(float exposure){
        linear([&](int i,RGB light,float alpha){
            RGB e=light*exposure;
            auto encode=[](float v){float t=tone(v);return .65f*root(t)+.35f*t;};
            float r=encode(e.r),g=encode(e.g),b=encode(e.b);
            float a=maxf(alpha,maxf(r,maxf(g,b)));
            float k=a>0?255/a:0;
            pixels[i*4]=static_cast<unsigned char>(r*k+.5f);
            pixels[i*4+1]=static_cast<unsigned char>(g*k+.5f);
            pixels[i*4+2]=static_cast<unsigned char>(b*k+.5f);
            pixels[i*4+3]=static_cast<unsigned char>(a*255+.5f);
        });
    }
};
} // namespace arc::hdr
