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
struct Stroke { float x,y,u,v,width,alpha,layer,age; };
struct Params {
    float x=200,y=420,u=960,v=246;
    float power=1, jitter=1, count=220;
    unsigned seed=42;
    float burst=1;
    // Negative sweep retains the original continuous beam.
    float sweep=-1,bend=0,ribbon=1,spread=1,gravity=300,speed=600,weave=0;
    float swirl=0,core=120,trail=1;
    float curl=0,cell=160,stream=0;
};
struct Random {
    unsigned state;
    float operator()(){
        state ^= state<<13; state ^= state>>17; state ^= state<<5;
        return (state>>8)/16777216.f;
    }
};
inline float clamp01(float x){return x<0?0:x>1?1:x;}
struct Point {
    float x,y;
    Point operator+(Point q)const{return {x+q.x,y+q.y};}
    Point operator*(float v)const{return {x*v,y*v};}
};
// Periodic, piecewise parabolic wave. No math library needed in Wasm.
inline float wave(float t){
    float x=2*(t-unsigned(t))-1;
    return 4*x*(1-(x<0?-x:x));
}
inline float phase(float seconds){return seconds-2*unsigned(seconds*.5f);}
inline float head(float age,float sweep){
    float t=sweep>0?clamp01(age/sweep):1;
    return t*(2-t);
}
inline Point path(Params p,float t,float offset=0){
    Point d{p.u-p.x,p.v-p.y};
    float length=root(d.x*d.x+d.y*d.y);
    Point normal=length>0?Point{-d.y/length,d.x/length}:Point{0,1};
    return Point{p.x,p.y}+d*t+normal*(4*t*(1-t)*(p.bend+offset));
}
// Closed-form radial twist, evaluated independently at each trail sample.
// The radius here is the unwarped radius at this instant, not a flow integral.
inline Point twist(Point d,float age,float speed,float core){
    if(speed==0 || age==0)return d;
    float theta=2*speed*core*age/(core*core+d.x*d.x+d.y*d.y);
    // Cayley step for theta/1024, then ten complex squarings.
    float z=theta/2048;
    float q=z*(1+z*z/3); // cubic approximation to tan(z)
    float c=(1-q*q)/(1+q*q), s=2*q/(1+q*q);
    for(int i=0;i<10;i++){
        float next=c*c-s*s;
        s=2*c*s;
        c=next;
    }
    float norm=1/root(c*c+s*s);
    return {(c*d.x-s*d.y)*norm,(s*d.x+c*d.y)*norm};
}
// 2D stream function: differentiated quintic value noise.
// Scale the potential by the cell width to keep velocity units independent.
inline float lattice(int x,int y,unsigned seed){
    unsigned n=unsigned(x)*0x9e3779b9u+unsigned(y)*0x85ebca6bu+seed;
    n=(n^(n>>16))*0x7feb352du;
    n=(n^(n>>15))*0x846ca68bu;
    return float((n^(n>>16))>>8)/8388608.f-1;
}
inline Point curlCell(Point p,unsigned seed){
    int x=int(p.x)-(p.x<int(p.x)), y=int(p.y)-(p.y<int(p.y));
    float u=p.x-x,v=p.y-y;
    auto smooth=[](float t){return t*t*t*(10+t*(6*t-15));};
    auto slope=[](float t){return 30*t*t*(1-t)*(1-t);};
    float a=lattice(x,y,seed),b=lattice(x+1,y,seed);
    float c=lattice(x,y+1,seed),d=lattice(x+1,y+1,seed);
    float cross=a-b-c+d;
    return {slope(v)*(c-a+smooth(u)*cross),-slope(u)*(b-a+smooth(v)*cross)};
}
inline Point flow(Point pos,unsigned seed,float scale){
    Point p=pos*(1/scale);
    Point large=curlCell(p,seed);
    Point small=curlCell({.8f*p.x-1.8f*p.y,1.8f*p.x+.8f*p.y},seed+711);
    return large*.52f+Point{.8f*small.x+1.8f*small.y,-1.8f*small.x+.8f*small.y}*.085f;
}
template<class Velocity>
inline Point midpoint(Point p,float time,float dt,Velocity velocity){
    Point half=p+velocity(p,time)*(.5f*dt);
    return p+velocity(half,time+.5f*dt)*dt;
}
// A moving emitter and tapered strands share a quadratic guide.
// Birth time, launch velocity and drag are independent of frame rate.
template<class Emit>
void motion(float seconds,Params p,Emit emit){
    float age=phase(seconds);
    unsigned base=p.seed*747796405u+(p.stream?0:unsigned(seconds*.5f)*2891336453u);
    float tip=head(age,p.sweep);
    float fade=clamp01(1-(age-p.sweep)/.48f);
    if(!p.stream && p.ribbon>0 && fade>0 && tip>0){
        for(int j=0;j<16;j++){
            Random r{(base+unsigned(j)*3266489917u)|1u};
            float offset=j? (r()-.5f)*p.jitter*115:0;
            float width=j?.45f+2*r()*r():8;
            float start=j?r()*.36f:0;
            float end=tip*(j?1-.12f*r():1);
            if(end<=start)continue;
            Point last=path(p,start,offset);
            float drift=(r()-.5f)*105;
            float shift=r(),amplitude=j?.38f+r()*.82f:.48f;
            for(int k=1;k<=80;k++){
                float f=k/80.f,t=start+(end-start)*f;
                float envelope=4*f*(1-f);
                float ripple=p.weave*wave(2+t*1.32f+shift-age*.64f)*amplitude;
                float delta=(offset+ripple+p.jitter*(age*drift+(r()-.5f)*(j?7:1)/(1+p.weave*.04f)))*clamp01(8*(tip-t));
                if(k==1)last=path(p,start,delta);
                Point next=path(p,t,delta);
                float w=(.2f+width*envelope)*p.power*p.ribbon;
                float alpha=fade*(j?.16f+.55f*envelope:1);
                emit(Stroke{last.x,last.y,next.x,next.y,w,alpha,j?1.f:0.f,0});
                last=next;
            }
        }
    }
    for(unsigned i=0;i<p.count;i++){
        Random r{(base+unsigned(i)*2246822519u)|1u};
        r();
        float birth=r()*p.sweep+r()*.07f;
        float a=age-birth,life=.35f+r()*(p.sweep==0?1.24f:.66f);
        float f=head(birth,p.sweep);
        if(p.stream){
            // Each particle restarts invisibly at a stable phase of the loop.
            a=phase(age+2*r());
            life=2;
            f=r();
        }
        if(a<0||a>=life)continue;
        Point origin=path(p,f);
        float dx=p.u-p.x,dy=p.v-p.y,len=root(dx*dx+dy*dy);
        Point axis=len>0?Point{dx/len,dy/len}:Point{1,0};
        Point side{-axis.y,axis.x};
        float speed=p.speed*(.15f+1.5f*r()*r());
        float lateral=(r()+r()-1)*p.spread;
        Point v=axis*(speed*(1-p.spread*.28f*r()))+side*(speed*lateral);
        float drag=.3f+r()*1.25f;
        // Fixed birth-relative steps. Reuse the same history for all tail points.
        constexpr int hz=120;
        Point history[2*hz+1];
        auto velocity=[&](Point q,float time){
            float k=1+drag*time;
            return v*(1/(k*k))+Point{0,p.gravity*time}+flow(q,p.seed,p.cell)*p.curl;
        };
        if(p.curl){
            history[0]=origin;
            for(int n=0;n<int(a*hz);n++)
                history[n+1]=midpoint(history[n],float(n)/hz,1.f/hz,velocity);
        }
        auto at=[&](float s){
            Point pos=origin+v*(s/(1+drag*s))+Point{0,p.gravity*s*s*.5f};
            if(p.curl){
                int n=int(s*hz);
                float t=float(n)/hz;
                pos=midpoint(history[n],t,s-t,velocity);
            }
            if(p.swirl==0)return pos;
            return Point{p.u,p.v}+twist({pos.x-p.u,pos.y-p.v},s,p.swirl,p.core);
        };
        float tail=(.006f+.064f*r()*r())*p.trail;
        float size=.35f+r()*r()*3.2f;
        float energy=1-a/life;
        if(p.stream){
            energy=clamp01(6*a)*clamp01(2*(life-a));
            tail*=1.8f;
        }
        float layer=r()<.16f?0.f:2.f;
        Point last=at(a);
        int segments=(p.curl||p.stream||p.swirl!=0||p.trail>1)?8:3;
        for(int j=1;j<=segments;j++){
            float delay=tail*j/segments;
            float k=segments==3?float(j):3.f*j/segments;
            Point next=at(a>delay?a-delay:0);
            emit(Stroke{last.x,last.y,next.x,next.y,size*p.power*(1.2f-.24f*k),
                        energy*(clamp01(1.3f-.3f*k)),layer,a/life});
            last=next;
        }
    }
}
// Evaluate any frame directly. Coordinates in 1200 x 675 design units.
template<class Emit>
void sample(float seconds, Params p, Emit emit){
    if(p.sweep>=0){motion(seconds,p,emit);return;}
    float t=seconds*24;
    Random rand{(p.seed*2654435761u + unsigned(t)*2246822519u)|1u};
    auto line=[&](float x,float y,float u,float v,float w,float a,float layer,float age=0){
        emit(Stroke{x,y,u,v,w,a,layer,age});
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
             (.8f+2*r()+depth*.55f)*power,fade*fade,3,agePulse/.85f);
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
        line(x,y,x-vx*trail,y-(vy+190*age)*trail,(.5f+2*r())*power,1-age*age,2,age);
    }
}
}
