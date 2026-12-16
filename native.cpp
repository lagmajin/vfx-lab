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
static double number(const char* text){
    std::size_t end=0;
    double x=std::stod(text,&end);
    if(text[end]||!std::isfinite(x))throw std::invalid_argument("not a number");
    return x;
}

int main(int argc,char** argv) try {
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
    double start=argc>1?number(argv[1]):seconds;
    if(start<0||start>6)return 2;
    seconds=float(start);
#if ARC_HDR_PRESET
    bool rgba=argc>=3 && std::string(argv[2])=="--rgba";
    if((argc>=3&&!rgba)||argc==4||argc>5)return 2;
    double count=argc==5?number(argv[3]):1;
    double fps=argc==5?number(argv[4]):30;
    if(count<1||count>360||count!=std::floor(count)||fps<1||fps>60||
       start+(count-1)/fps>6)return 2;
    static arc::hdr::Surface surface;
#ifdef ARC_PLUME_PRESET
    static arc::pyro::Plume plume;
#endif
    for(int i=0;i<int(count);i++){
        seconds=float(start+i/fps);
        surface.clear();
        auto add=[&](arc::Params model,arc::hdr::Style style,arc::hdr::Timing timing){
            style.gain*=timing.weight(seconds);
            if(style.gain>0)
                arc::sample(seconds-timing.start,model,[&](arc::Stroke s){surface.add(s,style);});
        };
#ifdef ARC_TIMED_LAYERS
        auto first=arc_preset::firstTime,second=arc_preset::secondTime;
#else
        arc::hdr::Timing first{},second{};
#endif
        add(p,arc_preset::firstStyle,first);
#ifdef ARC_PLUME_PRESET
        plume.composite(surface,seconds,{p.x,p.y},{p.u,p.v},p.seed,arc_preset::gas);
#endif
        if(arc_preset::dual)add(arc_preset::second,arc_preset::secondStyle,second);
        surface.resolve(arc_preset::exposure);
        if(rgba){
            std::cout.write(reinterpret_cast<const char*>(surface.pixels),sizeof(surface.pixels));
            if(!std::cout)return 1;
        }
    }
    if(rgba)return 0;
    std::cout<<"P6\n"<<w<<" "<<h<<"\n255\n";
    for(int i=0;i<4*w*h;i+=4){
        for(int j=0;j<3;j++)std::cout.put(char((surface.pixels[i+j]*surface.pixels[i+3]+127)/255));
    }
    return 0;
#endif
    if(argc>2)return 2;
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
catch(const std::exception& e){
    std::cerr<<"Invalid render request: "<<e.what()<<'\n';
    return 2;
}
