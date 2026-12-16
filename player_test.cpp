#include "scene.hpp"
#include <cassert>
#include <cstdio>
#include <limits>
#include <vector>

using namespace arc;
static Player player;
int main(){
    Scene scene{};
    scene.rear.model={428,557,749,557,.97f,0,70,42};
    scene.gas={1.5f,1,18,270,165,2.4f,.65f,-.8f,6,30,.85f,0,.85f,1,0};
    scene.exposure=1;
    constexpr int size=Player::width*Player::height;
    assert(!player.rgba(scene,-.01f) && !player.rgba(scene,6.01f));
    auto noop=[](int,int,hdr::RGB,float){assert(false);};
    assert(!player.linear(scene,std::numeric_limits<float>::quiet_NaN(),noop));
    struct Pixel {hdr::RGB light;float trans;};
    std::vector<Pixel> buffer(size);
    int pos=0;
    float peak=0,minT=1;
    bool ok=player.linear(scene,1.2f,[&](int x,int y,hdr::RGB light,float t){
        assert(x==pos%Player::width && y==pos/Player::width);
        assert(t>=0 && t<=1);
        assert(light.r>=0 && light.g>=0 && light.b>=0);
        if(light.r>peak)peak=light.r;
        if(t<minT)minT=t;
        buffer[pos++]={light,t};
    });
    assert(ok && pos==size && peak>1 && minT<1);
    const auto* rgba=player.rgba(scene,1.2f);
    int brighter=0;
    for(int i=0;i<size;i++)if(rgba[4*i+3]/255.f>1-buffer[i].trans+.01f)brighter++;
    assert(brighter>0);
    printf("peak R %.5f min transmission %.6f excess coverage %d/%d\n",peak,minT,brighter,size);
    scene.exposure=.125f;
    pos=0;
    ok=player.linear(scene,1.2f,[&](int,int,hdr::RGB light,float t){
        auto p=buffer[pos++];
        assert(p.light.r==light.r && p.light.g==light.g && p.light.b==light.b && p.trans==t);
    });
    assert(ok && pos==size);
    scene.gas.smoke=0;
    ok=player.linear(scene,1.2f,[](int,int,hdr::RGB,float t){assert(t==1);});
    assert(ok);
    scene.gas.flame=0;
    ok=player.linear(scene,0,[](int,int,hdr::RGB a,float t){
        assert(t==1 && a.r==0 && a.g==0 && a.b==0);
    });
    assert(ok);
}
