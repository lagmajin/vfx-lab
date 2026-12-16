#include "arc.hpp"
#include <algorithm>
#include <cassert>
#include <cmath>
#include <cstdio>
int main(){
    double radial=0,position=0,reverse=0;
    int samples=0;
    for(int core:{60,120,300})for(int speed:{-1200,-960,0,960,1200})
    for(int frame=0;frame<=96;frame++)for(int r=0;r<=1200;r+=5){
        float age=frame/60.f;
        arc::Point d{float(r),0};
        auto p=arc::twist(d,age,speed,core);
        auto q=arc::twist(p,age,-speed,core);
        double theta=2.*speed*core*age/(core*core+r*r);
        assert(std::isfinite(p.x)&&std::isfinite(p.y)&&std::isfinite(q.x)&&std::isfinite(q.y));
        if(!r||!speed||!frame)assert(p.x==r && p.y==0);
        radial=std::max(radial,std::abs(std::hypot(double(p.x),p.y)-r));
        position=std::max(position,std::hypot(p.x-r*std::cos(theta),p.y-r*std::sin(theta)));
        reverse=std::max(reverse,std::hypot(double(q.x)-r,q.y));
        samples++;
    }
    std::printf("%d samples: radial %.8f px, reference %.8f px, reverse %.8f px\n",
                samples,radial,position,reverse);
    assert(radial<.001 && position<.002 && reverse<.01);
    arc::Params p;
    p.sweep=.1f;p.count=650;p.swirl=1200;p.trail=3;p.core=60;
    unsigned n=0;
    arc::sample(.2f,p,[&](arc::Stroke a){
        assert(std::isfinite(a.x)&&std::isfinite(a.y)&&a.alpha>=0&&a.alpha<=1);
        n++;
    });
    assert(n==6480);
}
