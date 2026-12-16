// g++ -std=c++17 -O3 -ffp-contract=off -I. -Ipath/to/preset composite.cpp -o composite
// ./composite > comparison.ppm
#include "arc_preset.hpp"
#include <cstdio>
#include <vector>
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

using arc::hdr::RGB;
static arc::Player player;
constexpr int w=arc::Player::width,h=arc::Player::height;

static RGB background(int x,int y){
    float f=float(y)/h;
    float grid=(x%60<2 || y%60<2)?.78f:1;
    return (RGB{.09f,.21f,.46f}*(1-f)+RGB{.76f,1.15f,1.4f}*f)*grid;
}
static float display(float light){
    float t=arc::hdr::tone(light*arc_preset::scene.exposure);
    return 255*(.65f*arc::root(t)+.35f*t);
}
int main(){
#ifdef _WIN32
    _setmode(_fileno(stdout),_O_BINARY);
#endif
    const auto& scene=arc_preset::scene;
    std::vector<unsigned char> out(2*w*h*3);
    const auto* image=player.rgba(scene,arc_preset::seconds);
    if(!image)return 1;
    // Left: display-space straight alpha over an already tone-mapped background.
    for(int y=0;y<h;y++)for(int x=0;x<w;x++){
        auto src=image+4*(y*w+x);
        auto dst=out.data()+3*(y*2*w+x);
        RGB bg=background(x,y);
        float alpha=src[3]/255.f;
        dst[0]=src[0]*alpha+display(bg.r)*(1-alpha)+.5f;
        dst[1]=src[1]*alpha+display(bg.g)*(1-alpha)+.5f;
        dst[2]=src[2]*alpha+display(bg.b)*(1-alpha)+.5f;
    }
    // Right: compose in linear space, then expose and tone map once.
    bool ok=player.linear(scene,arc_preset::seconds,[&](int x,int y,RGB light,float trans){
        RGB result=light+background(x,y)*trans;
        auto dst=out.data()+3*(y*2*w+w+x);
        dst[0]=display(result.r)+.5f;
        dst[1]=display(result.g)+.5f;
        dst[2]=display(result.b)+.5f;
    });
    if(!ok)return 1;
    std::printf("P6\n%d %d\n255\n",2*w,h);
    return std::fwrite(out.data(),1,out.size(),stdout)==out.size()?0:1;
}
