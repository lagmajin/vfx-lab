#include "arc.hpp"
#include <cassert>
#include <cmath>
#include <vector>
int main(){
    std::vector<arc::Stroke> strokes;
    arc::sample(.4f,{},[&](auto s){ strokes.push_back(s); });
    int i=0, sparks=0;
    arc::sample(.4f,{},[&](auto s){
        auto a=strokes.at(i++);
        assert(a.x==s.x && a.y==s.y && a.u==s.u && a.v==s.v);
        assert(std::isfinite(s.width) && s.alpha>=0 && s.alpha<=1);
        sparks+=s.layer==2;
    });
    assert(sparks==220 && i==int(strokes.size()));
    arc::Params p;
    p.count=650;
    p.sweep=1;
    p.gravity=-1600;
    p.weave=260;
    p.spread=5;
    p.speed=1800;
    p.x=p.u;
    p.y=p.v;
    for(int frame=0;frame<=360;frame++){
        unsigned n=0;
        arc::sample(frame/60.f,p,[&](arc::Stroke a){
            assert(std::isfinite(a.x)&&std::isfinite(a.y)&&std::isfinite(a.u)&&std::isfinite(a.v));
            assert(a.width>=0 && a.alpha>=0 && a.alpha<=1);
            n++;
        });
        assert(n<=16*80+3*650);
    }
    p.ribbon=0;
    p.sweep=0;
    int particles=0;
    arc::sample(.2f,p,[&](arc::Stroke a){assert(a.layer!=1);particles++;});
    assert(particles==650*3);
}
