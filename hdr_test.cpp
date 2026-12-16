#include <initializer_list>
#include "hdr.hpp"
#include <cassert>
#include <cstdio>
using namespace arc::hdr;
static Surface surface;
int main(){
    arc::Stroke a{100,100,105,100,2,1,2,0};
    Style style{0,120,1,1};
    RGB start=color(a,style);
    a.age=1;
    RGB end=color(a,style);
    assert(start.r>start.g && end.g>end.r);
    int center=100*Surface::W+100;
    surface.clear();
    surface.add(a,style);
    float signal=surface.raw[center].g;
    assert(signal>1);
    surface.add(a,style);
    assert(surface.raw[center].g==signal*2);
    surface.resolve(1);
    assert(surface.pixels[center*4+3]>0);
    surface.clear();
    surface.resolve(1);
    for(auto byte:surface.pixels)assert(byte==0);
    for(float x:{.25f,1.f,4.f,8.f})
        std::printf("%.2f + %.2f: %.6f before, %.6f after\n",x,x,tone(x+x),minf(1,2*tone(x)));
}
