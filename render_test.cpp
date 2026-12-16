#include "render.hpp"
#include <cassert>
#include <iostream>

bool same(arc::Pixel x,arc::Pixel y){
    return x.r==y.r&&x.g==y.g&&x.b==y.b&&x.a==y.a;
}
int main(){
    using namespace arc;
    constexpr int w=512,h=256;
    for(int left:{0,192,384}){
        Image a(w*h);
        for(int y=96;y<160;y++)for(int x=left;x<left+128;x++)a[y*w+x]={1,.2f,.1f,1};
        auto b=a;
        auto cropped=detail::bloom(a,w,h,{left,96,left+128,160},16);
        auto full=detail::bloom(b,w,h,{0,0,w,h},16);
        assert(std::equal(a.begin(),a.end(),b.begin(),same));
        std::cout<<left<<" "<<cropped<<"/"<<full<<"\n";
    }
    Params p;
    p.x=p.u=0;p.y=p.v=0;
    for(float t:{0.f,.4f,6.f}){
        auto a=render(321,181,t,p);
        for(auto c:a)assert(c.r>=0&&c.g>=0&&c.b>=0&&c.r<=c.a&&c.g<=c.a&&c.b<=c.a&&c.a<=1.000001f);
    }
    Image ramp(w*h);
    for(int i=0;i<w*h;i++)ramp[i]={float(i%w)/w,0,0,1};
    auto old=ramp;
    detail::warp(ramp,w,h,220,128,1,.4f,1);
    assert(ramp[128*w+416].r<old[128*w+416].r);
    assert(ramp[128*w+436].r>old[128*w+436].r);
    assert(same(ramp[128*w+220],old[128*w+220]));
    try{render(4,4,0,{}, {}, Image(15));assert(false);}
    catch(const std::invalid_argument&){}
}
