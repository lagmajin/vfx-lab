#pragma once
#include "hdr.hpp"
#include "projection.hpp"
namespace arc::pyro {
struct Settings {
    float flame=0,smoke=0,wind=0,lift=220,noise=120,cooling=2.5f;
    float detail=0,start=-.8f,stop=6,width=30;
    float grain=0,hue=0,shade=0,smooth=0,pressure=0;
};
struct Field {
    float heat,density;
    Field operator+(Field q)const{return {heat+q.heat,density+q.density};}
    Field operator*(float k)const{return {heat*k,density*k};}
};
// Uniform slab. Approximate exp(-tau) by repeated squaring.
inline float transmission(float tau){
    float z=tau/128;
    float v=1-z+z*z*(.5f-z/6);
    for(int i=0;i<7;i++)v*=v;
    return clamp01(v);
}
struct Plume {
    static constexpr int W=240,H=135,N=W*H;
    // An optional per-instance cache for the 6 s editor. No extra storage
    // for single-frame exports. Slot zero represents the pre-roll at t=0.
    static constexpr int stride=10,slots=180/stride+1;
    struct Cache {Field states[slots][N];};
    Cache* cache=nullptr;
    int saved=0;
    unsigned steps=0;
    bool adjacent=false;
    Field grid[2][N],predicted[N],between[N];
    Point offsets[N];
    Projection<W,H> projection;
    float source[N];
    int frame=0;
    Settings cfg{0,0,0,0,0,0,0,0,0,0,0,0,0,0};
    Point from{},to{};
    unsigned seed=0;

    void reset(Point a,Point b,unsigned key,Settings s){
        from=a;to=b;seed=key;cfg=s;frame=0;saved=0;adjacent=false;
        Point d{b.x-a.x,b.y-a.y};
        float inv=1/(d.x*d.x+d.y*d.y+.001f);
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            grid[0][n]={};
            float x=i*5+2-a.x,y=j*5+2-a.y;
            float f=clamp01((x*d.x+y*d.y)*inv);
            x-=f*d.x;y-=f*d.y;
            float falloff=clamp01(1-(x*x+y*y)/(s.width*s.width));
            source[n]=falloff*falloff;
        }
    }
    static Field at(const Field* field,float x,float y){
        if(x<0||x>W-1||y<0||y>H-1)return {};
        int i=int(x),j=int(y),n=j*W+i;
        int dx=i<W-1?1:0,dy=j<H-1?W:0;
        float u=x-i,v=y-j;
        return (field[n]*(1-u)+field[n+dx]*u)*(1-v)
              +(field[n+dy]*(1-u)+field[n+dx+dy]*u)*v;
    }
    // Keep the corrected sample in the source stencil's component-wise range.
    static Field corrected(const Field* in,int i,int j,Point off,Field first,Field back,float mix){
        float x=i+off.x,y=j+off.y;
        if(x<0||x>=W-1||y<0||y>=H-1||i-off.x<0||i-off.x>=W-1||
           j-off.y<0||j-off.y>=H-1)return first;
        int k=int(y)*W+int(x);
        auto limit=[](float x,float a,float b,float c,float d){
            using hdr::minf;using hdr::maxf;
            float lo=minf(minf(a,b),minf(c,d)),hi=maxf(maxf(a,b),maxf(c,d));
            return minf(hi,maxf(lo,x));
        };
        Field old=in[j*W+i];
        Field r=first+(old+back*(-1))*(.5f*mix);
        Field a=in[k],b=in[k+1],c=in[k+W],d=in[k+W+1];
        return {limit(r.heat,a.heat,b.heat,c.heat,d.heat),
                limit(r.density,a.density,b.density,c.density,d.density)};
    }
    void step(){
        const Field* in=grid[frame&1];
        Field* out=grid[1-(frame&1)];
        float time=frame/30.f;
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            Point q{5.f*i+time*37,5.f*j+time*160};
            Point eddy=(flow(q,seed,92)+flow(q,seed+2,42)*.38f)*cfg.noise;
            float rise=cfg.lift*(.63f+.88f*in[n].heat);
            offsets[n]={-(cfg.wind+eddy.x)/150,(rise-eddy.y)/150};
        }
        projection.apply(offsets,int(cfg.pressure));
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            predicted[n]=at(in,i+offsets[n].x,j+offsets[n].y);
        }
        float clock=(frame-24)/30.f;
        bool feeding=clock>=cfg.start && clock<cfg.stop;
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            Field p=predicted[n];
            if(cfg.detail>0){
                Point d=offsets[n];
                Field back=at(predicted,i-d.x,j-d.y);
                p=corrected(in,i,j,d,p,back,cfg.detail);
            }
            float patch=source[n]==0?0:flow({i*5.f+time*49,j*5.f-time*16},seed+13,69).x;
            float pulse=.24f+.96f*clamp01(.35f+patch*.6f+.31f*wave(3+time*1.7f+i*.037f));
            float fuel=feeding?source[n]*pulse:0;
            out[n].heat=hdr::minf(1.6f,p.heat/(1+cfg.cooling/30)+.63f*fuel);
            out[n].density=hdr::minf(2.f,p.density*.981f+.13f*fuel+.015f*p.heat);
        }
        adjacent=true;
        ++frame;
        ++steps;
        if(cache && frame>=24 && (frame-24)%stride==0 && (frame-24)/stride==saved && saved<slots){
            for(int n=0;n<N;n++)cache->states[saved][n]=grid[frame&1][n];
            ++saved;
        }
    }
    void seek(float seconds,Point a,Point b,unsigned key,Settings s,bool needNext=false){
        int target=24+int(seconds*30+.00001f);
        if(frame==0||key!=seed||from.x!=a.x||from.y!=a.y||
           to.x!=b.x||to.y!=b.y||cfg.wind!=s.wind||cfg.lift!=s.lift||
           cfg.noise!=s.noise||cfg.cooling!=s.cooling||cfg.detail!=s.detail||
           cfg.pressure!=s.pressure||cfg.start!=s.start||cfg.stop!=s.stop||cfg.width!=s.width)reset(a,b,key,s);
        // A fractional frame needs both endpoints. Restoring a later
        // checkpoint by itself does not reconstruct the departure vectors.
        if(needNext&&frame==target+1&&adjacent)return;
        int index=(target-24)/stride;
        if(cache && saved && index>=0){
            if(index>=saved)index=saved-1;
            int stored=24+index*stride;
            if(frame>target || stored>frame){
                frame=stored;adjacent=false;
                for(int n=0;n<N;n++)grid[frame&1][n]=cache->states[index][n];
            }
        }
        if(frame>target)reset(a,b,key,s);
        while(frame<target)step();
        if(needNext)step();
    }
    static Field blend(const Field* left,const Field* right,Point d,int i,int j,float f){
        int n=j*W+i;
        Field linear=left[n]*(1-f)+right[n]*f;
        float forward=at(left,i+d.x*f,j+d.y*f).density;
        float backward=at(right,i-d.x*(1-f),j-d.y*(1-f)).density;
        float transported=forward*(1-f)+backward*f;
        return {linear.heat,.5f*(linear.density+transported)};
    }
    const Field* sampleTime(float seconds,Point a,Point b,unsigned key,Settings s){
        float frames=seconds*30;
        float f=frames-int(frames+.00001f);
        bool partial=s.smooth>0&&f>.00001f;
        seek(seconds,a,b,key,s,partial);
        if(!partial)return grid[frame&1];
        auto left=grid[1-(frame&1)],right=grid[frame&1];
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            between[n]=blend(left,right,offsets[n],i,j,f);
        }
        return between;
    }
    // Display-only offsets scroll in the wind. They never feed back into transport.
    Field visual(const Field* p,float x,float y,Settings s,float t)const{
        float u=(x-2)*.2f,v=(y-2)*.2f;
        Field base=at(p,u,v);
        if(s.grain==0 || base.density+base.heat<.0001f)return base;
        Point q{x-t*s.wind*.54f,y+t*s.lift*.72f};
        Point bend=flow(q,seed+147,52);
        Point ripple=flow(q+bend*7,seed+313,21);
        float scale=s.grain*clamp01(5*(base.density+base.heat));
        Field warped=at(p,u+scale*(bend.x*1.7f+ripple.x*.56f),
                          v+scale*(bend.y*1.35f+ripple.y*.58f));
        warped.heat*=1+scale*.135f*ripple.x;
        return warped;
    }
    void composite(hdr::Surface& surface,float seconds,Point a,Point b,unsigned key,Settings s){
        if(s.flame==0&&s.smoke==0)return;
        const Field* p=sampleTime(seconds,a,b,key,s);
        float time=p==between?seconds+.8f:frame/30.f;
        // The predictor is no longer needed. Reuse it for a top-down light pass.
        if(s.shade>0){
            for(int j=0;j<H;j++)for(int i=0;i<W;i++){
                int n=j*W+i;
                float above=j?predicted[n-W].density:1;
                float side=j&&i?predicted[n-W-1].density:1;
                predicted[n].density=(.65f*above+.35f*side)*transmission(p[n].density*s.smoke*.11f);
            }
        }
        // Attenuate the low-resolution bloom of the rear layer once.
        for(int j=0;j<surface.D;j++)for(int i=0;i<surface.B;i++){
            Field v=visual(p,4*i+1.5f,4*j+1.5f,s,time);
            auto& pixel=surface.small[j*surface.B+i];
            pixel=pixel*transmission(v.density*s.smoke);
        }
        for(int y=0;y<surface.H;y++)for(int x=0;x<surface.W;x++){
            Field v=visual(p,x,y,s,time);
            if(v.density+v.heat<.00001f)continue;
            float tau=v.density*s.smoke,T=transmission(tau);
            float integral=tau<.01f?1-tau*.5f:(1-T)/tau;
            float heat=v.heat,hot=heat*heat;
            hdr::RGB fire=hdr::RGB{1,.34f*hot,.042f*hot*hot}*(hot*hot*s.flame*integral*5);
            hdr::RGB haze=hdr::RGB{.068f,.082f,.113f}*((1-T)*(.4f+T));
            if(s.shade>0){
                float sky=at(predicted,(x-2)*.2f,(y-2)*.2f).density;
                float light=.1f+sky*.9f;
                hdr::RGB lit=hdr::RGB{.15f,.18f,.225f}*((1-T)*light);
                haze=haze*(1-s.shade)+lit*s.shade;
            }
            if(s.hue!=0 || s.grain>0){
                float h=clamp01(heat*.7f);
                auto tint=hdr::pigment(s.hue+5+43*h*h);
                float white=.04f*h*h*h*h;
                float blend=clamp01(2*s.grain+hdr::minf(s.hue,360-s.hue)/20);
                fire=fire*(1-blend)+(tint+hdr::RGB{white,white,white})*(hot*hot*s.flame*integral*3*blend);
            }
            int n=y*surface.W+x;
            surface.raw[n]=surface.raw[n]*T+fire+haze;
            surface.opacity[n]=1-T;
            auto& bloom=surface.small[(y/4)*surface.B+x/4];
            bloom=bloom+fire*(1.f/16);
        }
    }
};
}
