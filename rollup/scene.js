const hdr=new T.WebGLRenderTarget(1280,720,{type:T.HalfFloatType});
hdr.depthTexture=new T.DepthTexture(1280,720);
const pos=new Float32Array(150000),rgb=new Float32Array(pos.length);
const geom=new T.BufferGeometry();
geom.setAttribute('position',new T.BufferAttribute(pos,3));geom.setAttribute('color',new T.BufferAttribute(rgb,3));
const glow=new T.Mesh(geom,new T.MeshBasicMaterial({vertexColors:true,blending:T.AdditiveBlending,transparent:true,depthWrite:false,side:T.DoubleSide,fog:false}));
glow.frustumCulled=false;glow.material.forceSinglePass=true;scene.add(glow);
let cursor=0;
function streak(a,b,w,R,G,L){
  const d=b.clone().sub(a),o=d.clone().cross(cam.position.clone().sub(a)).normalize().multiplyScalar(w*.5);
  const x=a.clone().add(o),y=a.clone().sub(o),z=b.clone().add(o),q=b.clone().sub(o);
  for(const p of [x,y,z,z,y,q]){
    p.toArray(pos,cursor);rgb[cursor]=R;rgb[cursor+1]=G;rgb[cursor+2]=L;cursor+=3
  }
}
const full=new T.OrthographicCamera(-1,1,1,-1,0,1),quad=new T.PlaneGeometry(2,2);
function shader(frag,uniforms){
  const obj=new T.Mesh(quad,new T.ShaderMaterial({uniforms,vertexShader:'varying vec2 v; void main(){v=uv;gl_Position=vec4(position.xy,0.,1.);}',fragmentShader:'varying vec2 v;'+frag}));
  const s=new T.Scene();s.add(obj);return s
}
const small=()=>new T.WebGLRenderTarget(320,180,{type:T.HalfFloatType,depthBuffer:false});
const blur1=small(),blur2=small(),wide=small();
const uniforms={img:{value:hdr.texture},axis:{value:new T.Vector2()},cut:{value:1}};
const blur=shader(`uniform sampler2D img;uniform vec2 axis;uniform float cut;
void main(){vec3 sum=vec3(0.);for(int i=-6;i<=6;i++){
 float x=float(i);vec3 p=texture2D(img,v+axis*x).rgb;
 sum+=max(vec3(0.),min(p,vec3(26.))-cut)*exp(-.0625*x*x);}
 gl_FragColor=vec4(sum/6.94,1.);}`,uniforms);

function volumeTexture(data,w,h,d,format){
 const m=new T.Data3DTexture(data,w,h,d);
 m.format=format;m.minFilter=m.magFilter=T.LinearFilter;m.unpackAlignment=1;m.needsUpdate=true;
 return m
}
const density=new Uint8Array(112*80*88*4),grid=volumeTexture(density,112,80,88,T.RGBAFormat);
const grain=volumeTexture(Uint8Array.from({length:64**3},()=>rand()*255),64,64,64,T.RedFormat);
grain.wrapS=grain.wrapT=grain.wrapR=T.RepeatWrapping;
const volume=new T.WebGLRenderTarget(1280,720,{type:T.HalfFloatType,depthBuffer:false});
const flow=new Uint8Array(density.length),eddy=volumeTexture(flow,112,80,88,T.RGBAFormat);
const sub=new Uint8Array(224*160*176*4),fineGrid=volumeTexture(sub,224,160,176,T.RGBAFormat);
const covered=new Uint8Array(sub.length/2),coverage=volumeTexture(covered,224,160,176,T.RGFormat);
const illumination=new Uint8Array(112*80*88*4),scattered=volumeTexture(illumination,112,80,88,T.RGBAFormat);
const carbon=new Uint8Array(112*80*88),smut=volumeTexture(carbon,112,80,88,T.RedFormat);
const colors=new Uint8Array(651*4);
for(let i=0;i<651;i++){
 const white=spectrum[1950]/spectrum[3*i];
 for(let k=0;k<3;k++) colors[4*i+k]=Math.round(255*Math.min(1,spectrum[3*i+k]*white/spectrum[1950+k]));
 colors[4*i+3]=255;
}
const bb=new T.DataTexture(colors,651,1,T.RGBAFormat);
bb.minFilter=bb.magFilter=T.LinearFilter;bb.needsUpdate=true;
const warpBytes=new Uint8Array(112*80*88*4), warp=volumeTexture(warpBytes,112,80,88,T.RGBAFormat);

const params={warp:{value:warp},leak:{value:1},bb:{value:bb},smut:{value:smut},bounce:{value:1},scattered:{value:scattered},coverage:{value:coverage},heatMap:{value:0},matched:{value:0},fineGrid:{value:fineGrid},showMesh:{value:0},thermal:{value:0},eddy:{value:eddy},cloud:{value:grid},grain:{value:grain},depthMap:{value:hdr.depthTexture},eye:{value:cam.position},rotationCam:{value:new T.Matrix3()},time:{value:0},emission:{value:1}};
const smoke=shader(`
uniform highp sampler3D warp,cloud,grain,eddy,fineGrid,coverage,scattered,smut;
uniform sampler2D bb;
uniform sampler2D depthMap;
uniform vec3 eye;uniform mat3 rotationCam;
uniform float leak,bounce,time,emission,thermal,showMesh,heatMap,matched;
float detail(vec3 p){return texture(grain,p).x-.5;}
void main(){
 vec3 view=normalize(vec3((v*2.-1.)*vec2(.5948,.3346),-1.));
 vec3 ray=rotationCam*view;
 float d=texture2D(depthMap,v).x;
 float limit=28800./(4800.-d*4794.)/(-view.z);
 vec3 origin=vec3(-513.,-281.,-485.),size=vec3(1008.,720.,792.);
 vec3 a=(origin-eye)/ray,b=(origin+size-eye)/ray;
 vec3 lo=min(a,b),hi=max(a,b);
 float first=max(max(lo.x,lo.y),lo.z),last=min(limit,min(min(hi.x,hi.y),hi.z));
 float jitter=fract(dot(gl_FragCoord.xy,vec2(.75487766,.56984029)));
 vec3 rgb=vec3(0.);float tr=1.;
 for(int i=0;i<432;i++){
   float dist=first+(float(i)+jitter)*2.5;
   if(dist>=last||tr<.009)break;
   vec3 p=eye+dist*ray;
   vec3 uv=(p-origin)/size;
   float fold=0.;
   if(heatMap<.5 && showMesh<.5){
      vec3 d=(texture(warp,uv).xyz*255.-128.)/24.;
      vec3 h=vec3(1.25/112.,1.25/80.,-1.25/88.);
      vec3 delta=(texture(warp,uv+h).xyz-texture(warp,uv-h).xyz)*(255./48.);
      // Preserve the broad roll. Break only the edges at smaller scales.
      d=1.16*d+.54*delta.yzx+.85*sin(2.25*d.zxy+1.14*delta.xyz);
      fold=clamp(.53*d.x+.42*d.y,-1.,1.);
      uv+=d*12./size;
      if(any(lessThan(uv,vec3(0.)))||any(greaterThan(uv,vec3(1.))))continue;
   }
   vec4 coarse=texture(cloud,uv);vec3 q=coarse.rgb;
   if(q.r<.002)continue;
   vec4 child=texture(fineGrid,uv);
   vec2 coveragePair=texture(coverage,uv).rg;
   float cover=coveragePair.r;
   float soot=texture(smut,uv).r*(1.-cover)+coveragePair.g;
   vec4 mixGas=coarse*(1.-cover)+child;
   q=mixGas.rgb;
   float absorbed=mixGas.a;
   vec4 optics=texture(scattered,uv);
   vec3 radiance=pow(optics.rgb*(255./315.),vec3(2.));
   float kelvin=clamp(300.+4350.*q.g*255./155.,300.,6500.);
   vec3 planck=texture2D(bb,vec2((kelvin*.1+.5)/651.,.5)).rgb;
   if(heatMap>5.5){
      float opacity=1.-exp(-.085*(heatMap<6.5?soot:q.r));
      vec3 col=heatMap<6.5?mix(vec3(.035,.18,.43),vec3(.97,.73,.34),soot):planck*smoothstep(600.,2450.,kelvin);
      rgb+=tr*opacity*col;tr*=1.-opacity;
      continue;
   }
   if(heatMap>.5){
      float dp=optics.a*optics.a;
      vec3 power=vec3(.03,.36,1.)*dp+vec3(1.8,.62,.06)*smoothstep(.26,.86,dp);
      if(heatMap>1.5)power=radiance*vec3(2.,3.,5.);
      if(heatMap>2.5)power=vec3(2.5,.24,.025)*radiance.r;
      if(heatMap>3.5)power=vec3(.16,2.5,.09)*radiance.g;
      if(heatMap>4.5)power=vec3(.09,.36,2.5)*radiance.b;
      float opacity=1.-exp(-.048*q.r);
      rgb+=tr*opacity*power*5.;tr*=1.-opacity;
      continue;
   }
   if(showMesh>.5 && cover>.45){
      vec3 edge=abs(fract(uv*vec3(112.,80.,88.))-.5);
      float wire=smoothstep(.39,.48,max(edge.x,edge.y));
      float mask=.5*cover*(.055+.18*wire);
      rgb+=tr*mask*vec3(.008,.82,1.2);tr*=1.-mask;
   }
   if(thermal>0.){
      float T=1.+q.g*255./155.;
      float opacity=.018*smoothstep(1.15,1.32,T)+.62*smoothstep(thermal-.005,thermal+.005,T);
      vec3 tint=mix(vec3(.04,.2,.39),vec3(1.6,.38,.018),smoothstep(thermal-.005,thermal+.005,T));
      opacity=1.-sqrt(sqrt(1.-opacity));rgb+=tr*opacity*tint;tr*=1.-opacity;
      continue;
   }
   float n=detail(p/1450.-vec3(0.,.08*time,0.));
   vec3 spin=texture(eddy,uv).rgb-vec3(128./255.);
   float vortex=smoothstep(.025,.38,length(spin));
   float rho=(.44*q.r+1.26*soot)*(.66+1.5*vortex+.42*n)*(.145+.38*smoothstep(.7,2.9,time));
   rho*=exp(-.85*fold);
   float a=1.-exp(-.25*rho*mix(2.1,.84,smoothstep(.025,.32,q.g)));
   float temp=emission*max(0.,q.g-.157)*11.95;
   vec3 path=vec3(.49,.27+min(.27,max(0.,time)*.105),.51)-uv;
   float tau=0.;
   for(int j=0;j<6;j++){
      vec3 sampleGas=texture(cloud,uv+path*((float(j)+.5)/6.)).rgb;
      tau+=(.44*sampleGas.r+1.26*texture(smut,uv+path*((float(j)+.5)/6.)).r)*(1.-smoothstep(.09,.39,sampleGas.g));
   }
   float visible=exp(-tau*length(path)*2.9);
   float f=texture(eddy,uv).a;
   vec3 c=mix(vec3(.003,.004,.007),vec3(.052,.069,.089),f*f);
   c*=exp(-2.5*soot);
   float incandescent=pow(temp,3.)*1.25+pow(temp,7.)*.22;
   c+=planck*(incandescent*(.36+1.75*soot)+emission*(absorbed*1.3+q.b));
   c*=.32+1.64*vortex;
   c*=mix(.018,1.8,smoothstep(.25,.42,uv.y));
   if(matched<.5){
      float rim=smoothstep(.09,.60,absorbed+q.b*.7);
      // Emphasize the measured fine-scale departure from the parent value.
      float change=(absorbed-coarse.a)*4.+(q.b-coarse.b)*2.+(q.g-coarse.g)*7.;
      float contrast=clamp(1.+change,.46,1.5);
      float luminous=smoothstep(.12,.34,q.g)*smoothstep(.23,.41,uv.y);
      float hot=emission*luminous*rim;
      c+=hot*planck*(5.+10.*smoothstep(.21,.34,q.g))*(.36+vortex)*(.4+soot);
      c*=contrast*mix(.52,1.,smoothstep(.18,.35,uv.y));
      c+=emission*planck*rim*visible*q.r;
   }

   c+=bounce*emission*radiance*vec3(6.6,2.3,.92)*mix(.11,1.,smoothstep(.18,.39,uv.y))*(.52+vortex);
   // Accumulate only through the transmittance left by foreground smoke.
   float core=smoothstep(.195,.34,q.g+.043*fold);
   float gap=smoothstep(.13,.74,tr)*smoothstep(.23,.4,uv.y);
   vec3 whiteHot=mix(planck,vec3(1.,.78,.48),.48*core);
   c+=leak*emission*gap*core*whiteHot*(6.+24.*core)*(.45+vortex);
   rgb+=tr*min(1.,a)*c; tr*=1.-min(1.,a);
 }
 gl_FragColor=vec4(rgb,tr);
}`,params);
const composite=new T.WebGLRenderTarget(1280,720,{type:T.HalfFloatType,depthBuffer:false});
const mixScene=shader(`uniform sampler2D raw,vol;
void main(){
 vec4 sm=texture2D(vol,v);
 gl_FragColor=vec4(texture2D(raw,v).rgb*sm.a+sm.rgb,1.);
}`,{raw:{value:hdr.texture},vol:{value:volume.texture}});
const field=volumeTexture(new Uint8Array(56*40*44),56,40,44,T.RedFormat);
const screenPressure=new T.WebGLRenderTarget(320,180,{type:T.HalfFloatType,depthBuffer:false});
const rayParams={gridP:{value:field},rotationCam:params.rotationCam,eye:params.eye,depthTex:{value:hdr.depthTexture}};
const integrate=shader(`
uniform highp sampler3D gridP;
uniform mat3 rotationCam;uniform vec3 eye;uniform sampler2D depthTex;
void main(){
 vec3 view=normalize(vec3((2.*v-1.)*vec2(.5948,.3346),-1.));
 vec3 ray=rotationCam*view;
 float limit=28800./(4800.-texture2D(depthTex,v).r*4794.)/(-view.z);
 vec3 center=vec3(0.,-164.,-80.);
 vec3 dims=vec3(56.,40.,44.);
 float accum=0.;
 for(int i=0;i<79;i++){
   float t=360.+18.*float(i);
   if(t>limit)break;
   vec3 uv=((eye+t*ray-center)/18.+vec3(28.5,6.5,22.5))/dims;
   if(all(greaterThan(uv,vec3(0.)))&&all(lessThan(uv,vec3(1.))))
      accum+=texture(gridP,uv).r-128./255.;
 }
 gl_FragColor=vec4(accum,0.,0.,1.);
}`,rayParams);
const waveParams={tone:{value:1},pressure:{value:screenPressure.texture},activeWave:{value:1}};
const finish=shader(`uniform sampler2D raw,nearGlow,farGlow,pressure;
uniform float tone,time,activeWave;
void main(){
 vec2 dx=vec2(1./320.,0.),dy=vec2(0.,1./180.);
 vec2 grad=vec2(texture2D(pressure,v+dx).r-texture2D(pressure,v-dx).r,
               texture2D(pressure,v+dy).r-texture2D(pressure,v-dy).r);
 vec2 uv=clamp(v+clamp(grad,vec2(-1.5),vec2(1.5))*activeWave*vec2(.003,.005),.0,1.);
 float rim=min(1.,length(grad)); vec3 a=texture2D(raw,uv).rgb+(texture2D(nearGlow,uv).rgb*.13+texture2D(farGlow,uv).rgb*.098)*mix(1.,.45,tone);
 a+=activeWave*vec3(.38,.34,.28)*rim*.08;
 float vig=1.-.74*dot(v-.5,v-.5);
 a*=vig*vig;
 if(tone>.5){
    vec3 over=max(a-.48,vec3(0.));
    a=min(a,vec3(.48))+.42*log(1.+over/.42);
 }
 a=clamp((a*(2.51*a+.03))/(a*(2.43*a+.59)+.14),0.,1.);
 float noise=fract(sin(dot(gl_FragCoord.xy,vec2(51.13,97.93))+time)*43758.54);
 gl_FragColor=vec4(pow(a,vec3(.4545))+(noise-.5)*.021,1.);
}`,{...waveParams,raw:{value:composite.texture},nearGlow:{value:blur2.texture},farGlow:{value:wide.texture},time:{value:0}});
function pass(src,dst,x,y,cut){
 uniforms.img.value=src.texture;uniforms.axis.value.set(x/320,y/180);uniforms.cut.value=cut;r.setRenderTarget(dst);r.render(blur,full)
}
let frameIndex=0,fire=true,waves=true;
const seek=document.querySelector('#seek'),display=document.querySelector('output');
// Fast attack, then one second of gas time per second of playback.
const slow=new URLSearchParams(location.search).has("slow");const timeline=slow?Array.from({length:90},(_,i)=>i+17):Array.from({length:108},(_,i)=>{
 const t=i<3?(i-3)/30:i<15?(i-3)*.072:.864+(i-15)/30;
 return gasFrames.reduce((best,g,k)=>Math.abs(g[0]-t)<Math.abs(gasFrames[best][0]-t)?k:best,0);
});
function step(){frameIndex=(frameIndex+1)%timeline.length}
function draw(){
 const src=timeline[frameIndex];
 const block=atob(folds[src]);
 warpBytes.fill(128);
 for(let j=0;j<block.length;){
   const z=block.charCodeAt(j++),y=block.charCodeAt(j++),lo=block.charCodeAt(j++),hi=block.charCodeAt(j++);
   let k=4*((z*80+y)*112+lo);
   for(let x=lo;x<=hi;x++,k+=4){
     warpBytes[k]=block.charCodeAt(j++);warpBytes[k+1]=block.charCodeAt(j++);warpBytes[k+2]=block.charCodeAt(j++);
   }
 }
 warp.needsUpdate=true;
 const [t,rate,encoded,profile]=gasFrames[src],embers=sparks[src];
 const sec=frameIndex/30;seek.max=timeline.length-1;
 seek.value=frameIndex;display.value=sec.toFixed(2)+(slow?' s   /   3.00 s':' s   /   3.60 s');
 const kick=t<0?0:Math.exp(-t*8);
 const yaw=.19*sin(sec*.67-1);
 const dolly=1050-175*Math.sin(Math.PI*sec/3.6);
 cam.position.set(-100-dolly*sin(yaw),-66+sec*16,dolly*cos(yaw));
 cam.lookAt(52+kick*18*sin(t*173),-44+Math.min(130,Math.max(0,t)*47)+kick*32*cos(t*121),-90);cam.updateMatrixWorld();
 if(profile){
   const packed=atob(profile);
   for(let i=0;i<field.image.data.length;i++)field.image.data[i]=packed.charCodeAt(i);
   field.needsUpdate=true;
 }
 waveParams.activeWave.value=waves&&profile?1:0;
 params.rotationCam.value.setFromMatrix4(cam.matrixWorld);params.time.value=t;params.emission.value=fire?1:0;
 const bytes=atob(fineFrames[src]);
 covered.fill(0);sub.fill(0);
 for(let i=0;i<bytes.length;){
   const x=bytes.charCodeAt(i++)*2,y=bytes.charCodeAt(i++)*2,z=bytes.charCodeAt(i++)*2;
   for(let c=0;c<8;c++){
     const idx=4*((z+(c>>2))*224*160+(y+((c>>1)&1))*224+x+(c&1));
     sub[idx]=bytes.charCodeAt(i++);sub[idx+1]=bytes.charCodeAt(i++);sub[idx+2]=bytes.charCodeAt(i++);sub[idx+3]=bytes.charCodeAt(i++);covered[idx/2]=255;covered[idx/2+1]=bytes.charCodeAt(i++);
   }
 }
 coverage.needsUpdate=true;fineGrid.needsUpdate=true;
 const lum=atob(lightFrames[src]);let li=0;illumination.fill(0);carbon.fill(0);
 density.fill(0);flow.fill(128);for(let j=3;j<flow.length;j+=4)flow[j]=255;
 let hot=0,mx=0,my=0,mz=0;
 const data=atob(encoded);
 for(let i=0;i<data.length;){
   const z=data.charCodeAt(i++),y=data.charCodeAt(i++),x=data.charCodeAt(i++),end=data.charCodeAt(i++);
   let offset=4*((z*80+y)*112+x);
   for(let n=x;n<=end;n++){
     density[offset++]=data.charCodeAt(i++);density[offset++]=data.charCodeAt(i++);density[offset++]=data.charCodeAt(i++);density[offset++]=data.charCodeAt(i++);
     for(let j=offset-4;j<offset;j++)flow[j]=data.charCodeAt(i++);
     for(let j=offset-4;j<offset;j++)illumination[j]=lum.charCodeAt(li++);carbon[offset/4-1]=lum.charCodeAt(li++);
     const weight=density[offset-4]/255*Math.max(0,density[offset-3]/100-.16)**3;
     hot+=weight;mx+=weight*(n*.5-.25);my+=weight*(y*.5-.25);mz+=weight*(z*.5-.25);
   }
 }
 if(li!==lum.length)throw Error("light grid mismatch");smut.needsUpdate=true;scattered.needsUpdate=true;grid.needsUpdate=true;eddy.needsUpdate=true;
 const strength=fire&&!params.heatMap.value?Math.min(1.5,rate/1900+kick*.24+hot/7200):0;
 lights.forEach((l,i)=>{
   const a=i*2.4;
   l.position.set(159*cos(a)+(hot?18*(mx/hot-28):0),-164+(hot?18*(my/hot-6):0)+88*sin(i*6.8),-80+143*sin(a)+(hot?18*(mz/hot-22):0));
   l.intensity=strength*375000*(1+.12*sin(t*33+i));l.color.setRGB(1,.21+.15*kick,.038)
 });
 cursor=0;
 for(let i=0;!params.heatMap.value&&i<embers.length;i+=7){
   const p=new V(...embers.slice(i,i+3)),q=p.clone().sub(new V(...embers.slice(i+3,i+6))),l=embers[i+6];
   streak(p,q,1.2+l*1.9,14*l,4*l*l,.45*l*l)
 }
 if(cursor>pos.length)throw Error('overflow');
 geom.setDrawRange(0,cursor/3);geom.attributes.position.needsUpdate=geom.attributes.color.needsUpdate=true;
 r.setRenderTarget(hdr);r.render(scene,cam);
 if(profile){r.setRenderTarget(screenPressure);r.render(integrate,full)}
 r.setRenderTarget(volume);r.render(smoke,full);
 r.setRenderTarget(composite);r.render(mixScene,full);
 pass(composite,blur1,1,0,.92);pass(blur1,blur2,0,1,0);pass(blur2,blur1,3.7,0,0);pass(blur1,wide,0,3.7,0);
 finish.children[0].material.uniforms.time.value=t;
 r.setRenderTarget(null);r.render(finish,full)
}
let running=true,last=0,rem=0;
const play=document.querySelector('#play'),mode=document.querySelector('#mode');
const shock=document.querySelector("#wave");
shock.onclick=()=>{waves=!waves;shock.textContent="衝撃波 "+(waves?"ON":"OFF");draw()};
const heat=document.querySelector('#heat');
const choices=[0,6,7,1,2,3,4,5];
heat.onclick=()=>{params.heatMap.value=choices[(choices.indexOf(params.heatMap.value)+1)%choices.length];heat.textContent=['煤・黒体色','光の力積','散乱光','650 nm','550 nm','450 nm','煤濃度','黒体色'][params.heatMap.value];draw()};
for(const [id,slot,label] of [['bounce',params.bounce,'散乱光表示'],['tone',waveParams.tone,'白飛び抑制']]){
 const btn=document.querySelector('#'+id);
 btn.onclick=()=>{slot.value=1-slot.value;btn.textContent=label+(slot.value?' ON':' OFF');draw()};
}
const mesh=document.querySelector('#mesh');
mesh.onclick=()=>{params.showMesh.value=1-params.showMesh.value;mesh.textContent=params.showMesh.value?'細分域 ON':'細分域 OFF';draw()};
const thermal=document.querySelector('#thermal');
thermal.onclick=()=>{
 const choices=[0,1.32,1.42,1.52];
 const value=choices[(choices.indexOf(params.thermal.value)+1)%choices.length];
 params.thermal.value=value;
 thermal.textContent=value?'相対温度 ≥ '+value:'温度分布';
 draw();
};
function pause(){running=!running;play.textContent=running?'停止':'再生'}
play.onclick=pause;mode.onclick=()=>{fire=!fire;mode.textContent='発光 '+(fire?'ON':'OFF');draw()};
seek.oninput=()=>{if(running)pause();frameIndex=+seek.value;draw()};
onkeydown=e=>{if(e.code==='Space'&&e.target===document.body){e.preventDefault();pause()}};
let timer;
function show(){
 const nav=document.querySelector('nav');nav.classList.remove('hide');clearTimeout(timer);
 timer=setTimeout(()=>nav.classList.add('hide'),2600)
}
onpointermove=show;show();
function animate(now){
 if(running){rem+=Math.min(.15,(now-last)*.001);if(rem>=1/30){while(rem>=1/30){step();rem-=1/30}draw()}}
 last=now;requestAnimationFrame(animate)
}
draw();if(!capture)requestAnimationFrame(animate)
