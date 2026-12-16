#include "render.hpp"
#include <iostream>
#include <string>
#ifdef ARC_PRESET
#include "arc_preset.hpp"
#endif
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif
int main(int argc,char** argv){
#ifdef _WIN32
    _setmode(_fileno(stdout),_O_BINARY);
#endif
    constexpr int w=1200,h=675;
#ifdef ARC_PRESET
    auto p=arc_preset::params;
    arc::Look look{arc_preset::hue,arc_preset::glow,arc_preset::shock};
    float seconds=arc_preset::seconds;
#else
    arc::Params p{154,497,985,346,1.16f,.86f,490,42,1,.36f,-220,1.05f,3.6f,480,380};
    arc::Look look{184,1.4f,.4f};
    float seconds=.36f;
#endif
    if(argc>1)seconds=std::stof(argv[1]);
    if(!(seconds>=0 && seconds<=6))return 2;
#if ARC_HDR_PRESET
    static arc::hdr::Surface surface;
    auto add=[&](arc::Params model,arc::hdr::Style style){
        arc::sample(seconds,model,[&](arc::Stroke s){surface.add(s,style);});
    };
    add(p,arc_preset::firstStyle);
#ifdef ARC_PLUME_PRESET
    static arc::pyro::Plume plume;
    plume.composite(surface,seconds,{p.x,p.y},{p.u,p.v},p.seed,arc_preset::gas);
#endif
    if(arc_preset::dual)add(arc_preset::second,arc_preset::secondStyle);
    surface.resolve(arc_preset::exposure);
    if(argc>2 && std::string(argv[2])=="--rgba"){
        std::cout.write(reinterpret_cast<const char*>(surface.pixels),sizeof(surface.pixels));
        return 0;
    }
    std::cout<<"P6\n"<<w<<" "<<h<<"\n255\n";
    for(int i=0;i<4*w*h;i+=4){
        for(int j=0;j<3;j++)std::cout.put(char((surface.pixels[i+j]*surface.pixels[i+3]+127)/255));
    }
    return 0;
#endif
    arc::Image bg(w*h);
    for(int y=0;y<h;y++)for(int x=0;x<w;x++){
        float grid=(x%50==0 || y%50==0)?.012f:0;
        bg[y*w+x]={.002f+grid,.005f+grid,.016f+grid,1};
    }
    auto image=arc::render(w,h,seconds,p,look,std::move(bg));
    std::cout<<"P6\n"<<w<<" "<<h<<"\n255\n";
    for(auto c:image)for(float v:{c.r,c.g,c.b})
        std::cout.put(char(std::lround(255*std::pow(std::min(v,1.f),1/2.2f))));
}
