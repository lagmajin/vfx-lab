#pragma once
#ifndef __wasm__
#include <cmath>
#endif
namespace arc {
inline float root(float x){
#ifdef __wasm__
    return __builtin_sqrtf(x);
#else
    return std::sqrt(x);
#endif
}
struct Stroke { float x,y,u,v,width,alpha,layer; };
struct Params {
    float x=200,y=420,u=960,v=246;
    float power=1, jitter=1, count=220;
    unsigned seed=42;
    float burst=1;
};
struct Random {
    unsigned state;
    float operator()(){
        state ^= state<<13; state ^= state>>17; state ^= state<<5;
        return (state>>8)/16777216.f;
    }
};
// Evaluate any frame directly. Coordinates in 1200 x 675 design units.
template<class Emit>
void sample(float seconds, Params p, Emit emit){
    float t=seconds*24;
    Random rand{(p.seed*2654435761u + unsigned(t)*2246822519u)|1u};
    auto line=[&](float x,float y,float u,float v,float w,float a,float layer){
        emit(Stroke{x,y,u,v,w,a,layer});
    };
    // One shared pulse clock for emission, shell and screen distortion.
    float agePulse=seconds-unsigned(seconds);
    float flash=p.burst/(1+12*agePulse);
    float power=(1+.64f*flash)*p.power*(.86f+.28f*rand());
    line(p.x,p.y,p.u,p.v,6*power,1,0);
    for(int j=0;j<7;j++){
        float x=p.x,y=p.y,offset=0;
        float dx=p.u-p.x, dy=p.v-p.y;
        float inv=1/root(dx*dx+dy*dy+.001f);
        for(int i=1;i<=48;i++){
            float f=i/48.f;
            offset=.78f*offset+(rand()-.5f)*(12+j*6)*p.jitter;
            float deviation=offset*4*f*(1-f)*inv;
            float u=p.x+dx*f-dy*deviation;
            float v=p.y+dy*f+dx*deviation;
            line(x,y,u,v,(.6f+rand())*power,.8f,1);
            if(rand()<.052f){
                float bx=x,by=y,dx=rand()*32-16,dy=rand()*36-18;
                for(int k=0;k<7;k++){
                    float nx=bx+(dx+rand()*22-11)*p.jitter;
                    float ny=by+(dy+rand()*22-11)*p.jitter;
                    line(bx,by,nx,ny,1.2f*power,.7f-k*.09f,1);
                    bx=nx; by=ny;
                }
            }
            x=u;y=v;
        }
    }
    // Orthographic projection of a uniform sphere (Marsaglia disk map).
    // Art-directed deceleration and a separate gravity term.
    for(unsigned i=0;i<p.count*p.burst && agePulse<.85f;i++){
        Random r{(p.seed*2246822519u+i*3266489917u+unsigned(seconds)*668265263u)|1u};
        r();
        float x,y,d;
        do {x=2*r()-1; y=2*r()-1; d=x*x+y*y;} while(d>=1);
        float scale=2*root(1-d);
        float velocity=(540+180*r())*scale;
        float depth=1-2*d;
        float tail=agePulse-(.012f+.045f*r());
        if(tail<0) tail=0;
        auto travel=[&](float age){return velocity*age/(1+1.05f*age);};
        float a=travel(agePulse), b=travel(tail);
        float fade=1-agePulse/.85f;
        line(p.u+x*a,p.v+y*a+108*agePulse*agePulse,
             p.u+x*b,p.v+y*b+108*tail*tail,
             (.8f+2*r()+depth*.55f)*power,fade*fade,3);
    }
    // Stagger births and derive each trajectory from its own generation.
    for(unsigned i=0;i<p.count;i++){
        float time=seconds*1.45f+i*.618034f;
        unsigned gen=unsigned(time);
        float age=time-gen;
        Random r{(p.seed*747796405u+i*2891336453u+gen*277803737u)|1u};
        r();
        float dx,dy,d;
        do { dx=r()*2-1;dy=r()*2-1;d=dx*dx+dy*dy; } while(d>1||d<.001f);
        bool source=i%4==0;
        float speed=(source?180:405)*(.2f+r());
        float vx=dx*speed,vy=dy*speed;
        float x=(source?p.x:p.u)+age*vx,y=(source?p.y:p.v)+age*(vy+95*age);
        float trail=.013f+.082f*r()*r();
        line(x,y,x-vx*trail,y-(vy+190*age)*trail,(.5f+2*r())*power,1-age*age,2);
    }
}
}
