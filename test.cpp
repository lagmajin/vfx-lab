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
}
