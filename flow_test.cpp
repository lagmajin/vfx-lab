#include "arc.hpp"
#include <cassert>
#include <algorithm>
#include <cstdio>
#include <vector>

using arc::Point;
Point transport(Point x,int hz,bool second){
    auto v=[](Point q,float){return arc::flow(q,42,195)*325;};
    float dt=1.f/hz;
    for(int i=0;i<hz;i++)
        x=second?arc::midpoint(x,i*dt,dt,v):x+v(x,i*dt)*dt;
    return x;
}

int main(){
    for(bool second:{false,true})for(int hz:{30,60,120}){
        std::vector<float> error;
        for(int y=0;y<16;y++)for(int x=0;x<32;x++){
            Point start{(x+.5f)*37.5f,(y+.5f)*42.1875f};
            Point ref=transport(start,960,true),p=transport(start,hz,second);
            assert(std::isfinite(p.x)&&std::isfinite(p.y));
            error.push_back(std::hypot(p.x-ref.x,p.y-ref.y));
        }
        std::sort(error.begin(),error.end());
        std::printf("%s %d median %.5f p95 %.5f max %.5f px\n",second?"RK2":"Euler",hz,
                    (error[255]+error[256])/2,error[486],error.back());
        if(second&&hz==120)assert(error[486]<.06 && error.back()<1.1);
    }
    arc::Params p;
    p.stream=1;p.curl=325;p.cell=195;p.sweep=0;p.count=650;p.trail=2.65f;
    auto frame=[&](float t){
        std::vector<float> values;
        arc::sample(t,p,[&](arc::Stroke a){
            for(float v:{a.x,a.y,a.u,a.v,a.width,a.alpha,a.layer}){
                assert(std::isfinite(v));
                values.push_back(v);
            }
        });
        assert(values.size()==650*8*7);
        return values;
    };
    auto now=frame(.75f);
    assert(frame(1.75f)!=now);
    assert(frame(.75f)==now);
    assert(frame(2.75f)==now);
    assert(frame(0)==frame(6));
    p.curl=600;p.cell=80;p.speed=1800;p.spread=5;p.gravity=-1600;
    for(int i=0;i<60;i++)frame(i/30.f);
}
