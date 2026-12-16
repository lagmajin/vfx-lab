#pragma once
#include "hdr.hpp"
namespace arc::pyro {
struct Settings {
    float flame=0,smoke=0,wind=0,lift=220,noise=120,cooling=2.5f;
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
    Field grid[2][N];
    float source[N];
    int frame=-1;
    Settings cfg{};
    Point from{},to{};
    unsigned seed=0;

    void reset(Point a,Point b,unsigned key,Settings s){
        from=a;to=b;seed=key;cfg=s;frame=0;
        Point d{b.x-a.x,b.y-a.y};
        float inv=1/(d.x*d.x+d.y*d.y+.001f);
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            grid[0][n]={};
            float x=i*5+2-a.x,y=j*5+2-a.y;
            float f=clamp01((x*d.x+y*d.y)*inv);
            x-=f*d.x;y-=f*d.y;
            float falloff=clamp01(1-(x*x+y*y)/900);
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
    void step(){
        const Field* in=grid[frame&1];
        Field* out=grid[1-(frame&1)];
        float time=frame/30.f;
        for(int j=0;j<H;j++)for(int i=0;i<W;i++){
            int n=j*W+i;
            Point q{5.f*i+time*37,5.f*j+time*160};
            Point eddy=(flow(q,seed,92)+flow(q,seed+2,42)*.38f)*cfg.noise;
            float rise=cfg.lift*(.63f+.88f*in[n].heat);
            Field p=at(in,i-(cfg.wind+eddy.x)/150,j+(rise-eddy.y)/150);
            float patch=source[n]==0?0:flow({i*5.f+time*49,j*5.f-time*16},seed+13,69).x;
            float pulse=.24f+.96f*clamp01(.35f+patch*.6f+.31f*wave(3+time*1.7f+i*.037f));
            float fuel=source[n]*pulse;
            out[n].heat=hdr::minf(1.6f,p.heat/(1+cfg.cooling/30)+.63f*fuel);
            out[n].density=hdr::minf(2.f,p.density*.981f+.13f*fuel+.015f*p.heat);
        }
        ++frame;
    }
    void seek(float seconds,Point a,Point b,unsigned key,Settings s){
        int target=24+int(seconds*30+.00001f);
        if(frame<0||frame>target||key!=seed||from.x!=a.x||from.y!=a.y||
           to.x!=b.x||to.y!=b.y||cfg.wind!=s.wind||cfg.lift!=s.lift||
           cfg.noise!=s.noise||cfg.cooling!=s.cooling)reset(a,b,key,s);
        while(frame<target)step();
    }
    void composite(hdr::Surface& surface,float seconds,Point a,Point b,unsigned key,Settings s){
        if(s.flame==0&&s.smoke==0)return;
        seek(seconds,a,b,key,s);
        const Field* p=grid[frame&1];
        // Attenuate the low-resolution bloom of the rear layer once.
        for(int j=0;j<surface.D;j++)for(int i=0;i<surface.B;i++){
            Field v=at(p,(4*i-.5f)/5,(4*j-.5f)/5);
            auto& pixel=surface.small[j*surface.B+i];
            pixel=pixel*transmission(v.density*s.smoke);
        }
        for(int y=0;y<surface.H;y++)for(int x=0;x<surface.W;x++){
            Field v=at(p,(x-2)*.2f,(y-2)*.2f);
            if(v.density+v.heat<.00001f)continue;
            float tau=v.density*s.smoke,T=transmission(tau);
            float integral=tau<.01f?1-tau*.5f:(1-T)/tau;
            float heat=v.heat,hot=heat*heat;
            hdr::RGB fire=hdr::RGB{1,.34f*hot,.042f*hot*hot}*(hot*hot*s.flame*integral*5);
            hdr::RGB haze=hdr::RGB{.068f,.082f,.113f}*((1-T)*(.4f+T));
            int n=y*surface.W+x;
            surface.raw[n]=surface.raw[n]*T+fire+haze;
            surface.opacity[n]=1-T;
            auto& bloom=surface.small[(y/4)*surface.B+x/4];
            bloom=bloom+fire*(1.f/16);
        }
    }
};
}
