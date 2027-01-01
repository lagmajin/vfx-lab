const canvas=document.querySelector("canvas"),T=THREE,ctx=canvas.getContext("2d");
const r=new T.WebGLRenderer({antialias:true,alpha:true,preserveDrawingBuffer:true});
r.setSize(1280,720);
const scene=new T.Scene(),camera=new T.PerspectiveCamera(37,16/9,.1,60);
let seed=953;
function rand(){seed=seed*16807%2147483647;return seed/2147483647}
const texels=new Uint8Array(480*320*4);
const clock={value:0},map={value:new T.DataTexture(texels,480,320)};
map.value.minFilter=map.value.magFilter=T.LinearFilter;
let lastField=-1;
function updateField(i){
 if(i===lastField)return;
 const data=atob(fields[i]);
 for(let j=0;j<data.length;j++)texels[j]=data.charCodeAt(j);
 map.value.needsUpdate=true;lastField=i;
}
function lut(s,w,h){
 const m=new T.DataTexture(Uint8Array.from(atob(s),c=>c.charCodeAt(0)),w,h);
 m.minFilter=m.magFilter=T.LinearFilter;m.needsUpdate=true;return {value:m};
}
const fissures=document.createElement('canvas');
fissures.width=1200;fissures.height=690;
const brush=fissures.getContext('2d'), fractures=new T.CanvasTexture(fissures);
fractures.flipY=false;fractures.generateMipmaps=false;fractures.minFilter=T.LinearFilter;
const active=new Map();
let prev=-1;
function damage(i){
 if(i<=prev){active.clear();prev=-1}
 for(let f=prev+1;f<=Math.min(i,224);f++)
   for(const [id,x,y,u,v,z] of changes[f])active.set(id,[x,y,u,v,z,f]);
 prev=i;
 brush.fillStyle='black';brush.fillRect(0,0,1200,690);
 brush.lineCap='round';brush.globalCompositeOperation='lighter';
 for(const [x,y,u,v,z,f] of active.values()){
   const hot=Math.exp(-(i-f)*.42);
   brush.strokeStyle='rgb('+Math.round(80+z*28)+','+Math.round(200*hot)+',0)';
   brush.lineWidth=.55+.34*z;
   brush.beginPath();brush.moveTo(x*15,y*15);brush.lineTo(u*15,v*15);brush.stroke();
 }
 brush.globalCompositeOperation='source-over';fractures.needsUpdate=true;
}
const optical={fractures:{value:fractures},foil:lut(reflectance,4096,1),front:lut(layers[0],1120,644),middle:lut(layers[1],1120,644),back:lut(layers[2],1120,644),debugTir:{value:location.search.includes('tir')?1:0}};
const vs=`
varying vec3 pos,norm,world;
uniform vec2 shift;
void main(){
 pos=position+vec3(shift,0.);
 norm=mat3(modelMatrix)*normal;
 world=(modelMatrix*vec4(position,1.)).xyz;
 gl_Position=projectionMatrix*viewMatrix*vec4(world,1.);
}`;
const fs=`
varying vec3 pos,norm,world;
uniform float t,freeBody;
uniform sampler2D fractures,frost,foil,front,middle,back;
uniform vec3 planes[20];
uniform int sides;
uniform float debugTir;
uniform mat4 modelMatrix;
vec3 sky(vec3 d,vec3 hit){
 vec2 p=d.xy/(.48+abs(d.z))+.07*hit.xy;
 float soft=exp(-2.5*dot(p,p));
 float strip=exp(-abs(p.y-.43+.28*p.x)*35.);
 float pane=exp(-abs(p.x+.58-.13*p.y)*25.);
 return vec3(.016,.046,.096)+soft*vec3(.04,.24,.37)+
 vec3(.64,.89,1.)*(strip*2.4+pane*1.3+pow(max(0.,d.y),6.)*.85)
 +vec3(.2,.37,.48)*smoothstep(.83,.97,sin(12.*p.x-5.*p.y))*.33;
}
float exitFace(vec3 o,vec3 d,out vec3 face){
 face=vec3(0.,0.,sign(d.z));
 float len=abs(d.z)<.00001?1e4:(face.z*.09-o.z)/d.z;
 bool broken=false;
 for(int j=0;j<20;j++){
   if(j>=(broken?sides:4))break;
   vec3 e=planes[j];
   if(!broken)e=j==0?vec3(1,0,4):j==1?vec3(-1,0,4):j==2?vec3(0,1,2.3):vec3(0,-1,2.3);
   float a=dot(e.xy,d.xy);
   if(a>.00001){
      float h=(e.z-dot(e.xy,o.xy))/a;
      if(h>0. && h<len){len=h;face=vec3(e.xy,0.);}
   }
 }
 return max(0.,len);
}
float hash(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
float noise(vec2 p){
 vec2 a=floor(p),b=fract(p);b=b*b*(3.-2.*b);
 return mix(mix(hash(a),hash(a+vec2(1,0)),b.x),mix(hash(a+vec2(0,1)),hash(a+1.),b.x),b.y);
}
void main(){
 vec2 p=pos.xy;
 vec3 n=normalize(norm),v=normalize(cameraPosition-world);
 vec2 uv=p/vec2(8.,4.6)+.5;
 uv+=.009*(vec2(noise(1.8*p),noise(1.9*p+3.))-.5);
 uv+=.0032*(vec2(noise(9.*p),noise(10.*p+7.))-.5);
 vec3 field=texture2D(frost,uv).rgb;
 float ice=field.r;
 float dend=field.b*(.26+.74*field.g);
 float rim=field.g*smoothstep(.01,.3,ice)*(1.-ice);
 float slope=texture2D(frost,uv+vec2(.002,0)).b-texture2D(frost,uv-vec2(.002,0)).b;
 n=normalize(n+vec3(slope*(.035+.12*field.g),ice*.025*noise(20.*p),0.));
 float f=noise(p*2.)+.55*noise(p*5.)+.26*noise(p*19.)+.17*noise(p*74.);
 mat3 rot=mat3(modelMatrix);
 float edge=1.-abs(normalize(cross(dFdx(pos),dFdy(pos))).z);
 if(edge>.5 && freeBody<.5 && abs(p.x)<3.999 && abs(p.y)<2.299) discard;
 vec3 normal=normalize(n+ice*.056*vec3(noise(4.*p)-.5,noise(5.*p+3.)-.5,0.));
 if(dot(normal,v)<.01)normal=normalize(norm);
 float F=texture2D(foil,vec2(clamp(dot(normal,v),0.,1.),.5)).r;
 vec3 reflected=sky(reflect(-v,normal),world);
 vec3 col=reflected*F;
 vec3 throughput=vec3(1.-F);
 vec3 d=refract(-v,normal,1./1.31)*rot;
 vec3 o=pos;
 float tir=0.;
 for(int bounce=0;bounce<5;bounce++){
    vec3 face;
    float path=exitFace(o,d,face);
    if(path<.000001)break;
    float tau=0.,glint=0.;
    if(abs(d.z)>.0001){
      for(int j=0;j<3;j++){
         float h=(.057*float(1-j)-o.z)/d.z;
         if(h<0.||h>path)continue;
         vec2 q=(o.xy+h*d.xy)/vec2(8.,4.6)+.5;
         vec4 m=j==0?texture2D(front,q):j==1?texture2D(middle,q):texture2D(back,q);
         vec2 xy=(m.rg-.502)*2./max(.22,m.b);
         vec3 bn=normalize(vec3(xy,-sign(d.z)*sqrt(max(.001,1.-dot(xy,xy)))));
         float bf=texture2D(foil,vec2(abs(dot(d,bn)),.5)).g;
         float crack=m.a*.24;
         tau+=ice*(.52*m.b+1.75*crack);
         glint+=ice*(m.b*(.08+.94*bf)+crack*.6);
      }
    }
    vec3 tr=exp(-path*vec3(1.65,.52,.23)-tau);
    col+=throughput*((1.-tr)*vec3(.065,.23,.32)+glint*vec3(.49,.86,1.));
    throughput*=tr;
    o+=path*d;
    float c=clamp(dot(d,face),0.,1.);
    vec3 outRay=refract(d,-face,1.31);
    if(dot(outRay,outRay)<.001){tir+=1.;}
    else{
      float R=texture2D(foil,vec2(c,.5)).g;
      col+=throughput*(1.-R)*sky(rot*outRay,world+rot*(o-pos));
      throughput*=R;
    }
    if(throughput.b<.025)break;
    d=reflect(d,face);o+=.00001*d;
 }
 col+=vec3(.26,.56,.68)*ice*(.09+.14*f*f+.82*dend)+vec3(.38,.94,1.)*.68*rim;
 vec2 at=p/vec2(8.,4.6)+.5;
 vec2 seam=texture2D(fractures,at).rg;
 vec2 off=vec2(.0011,.00155);
 float lip=texture2D(fractures,at+off).r;
 float shadow=texture2D(fractures,at-off).r;
 float depth=texture2D(fractures,at+(refract(-v,normal,1./1.31)*rot).xy*vec2(.013,.022)).r;
 col*=1.-.68*max(seam.r,shadow*.77);
 col+=vec3(.58,.85,1.)*(lip*(.52+.46*noise(p*46.))+.32*depth+.22*seam.r)+seam.g*vec3(.86,1.,1.);

 if(edge>.5){
   float band=noise(vec2(pos.z*75.,length(p)*37.));
   col=mix(col,vec3(.08,.36,.54)+reflected*.59,.68)+vec3(.27,.52,.68)*band;
 }
 if(debugTir>.5)col=tir>0.?vec3(1.,.32,.06):col*.28;
 gl_FragColor=vec4(col,.32+ice*.66);
}`;
// Build a single extruded mesh per connected set. Cancel shared walls.
for(const body of tracks){
 body.polys=body.cells.map(i=>blocks[body.id].polys[i]);body.axis=blocks[body.id].axis;
 const [cx,cy]=body.origin,pts=[],edges=new Map();
 const key=a=>a[0]+','+a[1];
 function point(a,z){pts.push(a[0]-cx,a[1]-cy,z)}
 const h=.09;
 for(const poly of body.polys){
   const v=[];
   for(let k=0;k<poly.length;k+=2)v.push([poly[k],poly[k+1]]);
   for(let k=1;k<v.length-1;k++){
     point(v[0],h);point(v[k],h);point(v[k+1],h);
     point(v[0],-h);point(v[k+1],-h);point(v[k],-h);
   }
   for(let k=0;k<v.length;k++){
     const a=v[k],b=v[(k+1)%v.length],id=[key(a),key(b)].sort().join('/');
     if(edges.has(id))edges.delete(id);else edges.set(id,[a,b]);
   }
 }
 for(const [a,b] of edges.values()){
   point(a,-h);point(b,-h);point(b,h);
   point(a,-h);point(b,h);point(a,h);
 }
 const g=new T.BufferGeometry();g.setAttribute('position',new T.Float32BufferAttribute(pts,3));g.computeVertexNormals();
 const mat=new T.ShaderMaterial({vertexShader:vs,fragmentShader:fs,transparent:true,uniforms:{...optical,
 planes:{value:Array.from({length:20},()=>new T.Vector3())},sides:{value:4},t:clock,freeBody:{value:0},frost:map,shift:{value:new T.Vector2(cx,cy)}}});
 body.mesh=new T.Mesh(g,mat);body.spin=new T.Vector3(...body.axis).normalize();scene.add(body.mesh);
}
const grains=new T.BufferGeometry();
const xyz=new Float32Array(powder.length*3),radius=new Float32Array(powder.length),fade=new Float32Array(powder.length);
grains.setAttribute('position',new T.BufferAttribute(xyz,3));
grains.setAttribute('radius',new T.BufferAttribute(radius,1));
grains.setAttribute('fade',new T.BufferAttribute(fade,1));
const flecks=new T.Points(grains,new T.ShaderMaterial({
 transparent:true,depthWrite:false,blending:T.AdditiveBlending,
 vertexShader:`attribute float radius,fade;varying float a;void main(){
 vec4 p=modelViewMatrix*vec4(position,1.);a=fade;
 gl_Position=projectionMatrix*p;gl_PointSize=clamp(radius*(radius>4.?67.:23.)/max(1.,-p.z),2.5,42.);}`,
 fragmentShader:`varying float a;void main(){vec2 d=gl_PointCoord-.5;
 float r=dot(d,d);if(r>.25)discard;
 if(a>1.){
    float beams=exp(-140.*abs(d.x*d.y))*exp(-12.*r);
    gl_FragColor=vec4(.64,.94,1.,(a-1.)*(beams+.74*exp(-23.*r)));return;
 }
 gl_FragColor=vec4(.68,.91,1.,a*(.55*exp(-10.*r)+1.2*exp(-32.*r)));}`
}));
flecks.frustumCulled=false;flecks.renderOrder=2;scene.add(flecks);
function updateDust(frame){
 let count=0;
 for(const d of powder){
   const age=frame-d[0],k=2+3*age;
   if(age<0||k>=d.length)continue;
   const j=count*3;xyz[j]=d[k];xyz[j+1]=d[k+1];xyz[j+2]=d[k+2];
   radius[count]=d[1]*(1+age*.012);fade[count]=Math.pow(1-age/58,1.3)+(d[1]>4.?1:0);count++;
 }
 grains.setDrawRange(0,count);
 for(const a of Object.values(grains.attributes))a.needsUpdate=true;
}
const dust=Array.from({length:1800},()=>[rand()*1280,rand()*720,rand(),rand()*6.28]);
const raw=new T.WebGLRenderTarget(1280,720);
raw.depthTexture=new T.DepthTexture(1280,720);
const vox=new Uint8Array(100*64*48*2);
const grid=new T.Data3DTexture(vox,100,64,48);
grid.format=T.RGFormat;grid.minFilter=grid.magFilter=T.LinearFilter;grid.unpackAlignment=1;
const ortho=new T.OrthographicCamera(-1,1,1,-1,0,1);
const hazeScene=new T.Scene();
const view={value:new T.Matrix3()};
const mat=new T.ShaderMaterial({
 uniforms:{raw:{value:raw.texture},depth:{value:raw.depthTexture},volume:{value:grid},eye:{value:camera.position},rot:view,time:clock},
 vertexShader:`varying vec2 uv0;
 void main(){uv0=uv;gl_Position=vec4(position.xy,0.,1.);}`,
 fragmentShader:`
 varying vec2 uv0;
 uniform sampler2D raw,depth;
 uniform highp sampler3D volume;
 uniform vec3 eye;uniform mat3 rot;uniform float time;
 float dens(vec3 p){float r=texture(volume,p).r*1.59375;return r*r;}
 void main(){
  vec4 base=texture2D(raw,uv0);
  vec3 local=normalize(vec3((uv0*2.-1.)*vec2(.5948,.3346),-1.));
  vec3 d=rot*local;
  float z=texture2D(depth,uv0).x;
  float end=6./(60.-59.9*z)/(-local.z);
  vec3 box=vec3(11.,7.04,5.28);
  vec3 a=(-box*.5-eye)/d,b=(box*.5-eye)/d;
  vec3 lo=min(a,b),hi=max(a,b);
  float nearT=max(lo.x,max(lo.y,lo.z)),farT=min(end,min(hi.x,min(hi.y,hi.z)));
  float jitter=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))));
  float tr=1.;vec3 rgb=vec3(0.);
  for(int i=0;i<116;i++){
    float t=nearT+(.078*(float(i)+jitter));if(t>=farT||tr<.015)break;
    vec3 p=eye+d*t;
    vec3 u=p/box+.5;
    vec2 q=texture(volume,u).rg;
    if(q.r<.017)continue;
    float rho=q.r*q.r*2.54;
    float wave=sin(p.x*13.+sin(p.z*9.+time*2.)+p.y*6.-time*3.)*sin(p.z*17.+p.y*11.+time);
    vec3 swirl=p*5.+vec3(0.,time*1.5,-time);
    swirl+=sin(swirl.yzx*.83+time)*1.3;
    float curl=dot(sin(swirl)*cos(swirl.zxy),vec3(.68));
    rho*=clamp(.75+.56*wave+.66*curl,.045,1.8);
    float opacity=1.-exp(-.078*.82*rho);
    vec3 sun=normalize(vec3(-.55,.83,-.44));
    float tau=0.;
    for(int j=1;j<=4;j++)tau+=dens(u+sun*(.24*float(j))/box)*.24;
    float phase=.68/pow(1.16-.8*dot(d,sun),1.5);
    vec3 c=vec3(.15,.23,.39)+vec3(.66,.75,.84)*phase*exp(-tau*1.4);
    c+=vec3(.18,.42,.68)*sqrt(q.g)*.64+vec3(.22,.06,.32)*smoothstep(-2.,2.,p.x);
    rgb+=tr*opacity*min(c,vec3(.92,.97,1.));tr*=1.-opacity;
  }
  gl_FragColor=vec4(rgb+tr*base.rgb,1.-tr+tr*base.a);
 }`
});
hazeScene.add(new T.Mesh(new T.PlaneGeometry(2,2),mat));
function renderVeil(frame){
 if(frame<98){r.render(scene,camera);return}
 const str=atob(mist[frame-98]);
 vox.fill(0);
 for(let k=0;k<str.length;){
  const z=str.charCodeAt(k++),y=str.charCodeAt(k++),x=str.charCodeAt(k++),end=str.charCodeAt(k++);
  let j=2*(x+100*(y+64*z));
  for(let l=x;l<=end;l++){vox[j++]=str.charCodeAt(k++);vox[j++]=str.charCodeAt(k++)}
 }
 grid.needsUpdate=true;
 r.setRenderTarget(raw);r.render(scene,camera);view.value.setFromMatrix4(camera.matrixWorld);
 r.setRenderTarget(null);r.render(hazeScene,ortho);
}

let frameIndex=0;
function draw(){
 updateField(Math.min(119,frameIndex));
 damage(frameIndex);
 const travel=frameIndex/30,t=clock.value=travel;
 camera.position.set(2.7*Math.cos(travel*.73),.44+.33*Math.sin(travel),9.15+.7*Math.cos(travel*1.15));camera.lookAt(0,0,0);
 for(const body of tracks){
   body.mesh.visible=frameIndex>=body.birth && frameIndex<body.end;
   if(!body.mesh.visible)continue;
   const i=4*(frameIndex-body.birth);
   body.mesh.position.fromArray(body.track,i);
   body.mesh.quaternion.setFromAxisAngle(body.spin,body.track[i+3]);
   body.mesh.material.uniforms.freeBody.value=frameIndex>=body.start?1:0;
 }
 updateDust(frameIndex);renderVeil(frameIndex);
 const bg=ctx.createRadialGradient(640,350,0,640,340,720);
 bg.addColorStop(0,'#197397');bg.addColorStop(.5,'#092c4a');bg.addColorStop(1,'#010411');
 ctx.fillStyle=bg;ctx.fillRect(0,0,1280,720);
 ctx.save();ctx.translate(0,1180);ctx.scale(1,-.85);ctx.globalAlpha=.27;ctx.filter='blur(5px)';ctx.drawImage(r.domElement,0,0);ctx.restore();
 ctx.drawImage(r.domElement,0,0);ctx.save();ctx.globalCompositeOperation='lighter';
 ctx.filter='blur(10px)';ctx.globalAlpha=.12;ctx.drawImage(r.domElement,0,0);ctx.filter='none';
 for(const [x,y,a,b] of dust){
  const px=x,py=(y+55*travel*a)%720;
  ctx.globalAlpha=a*.24;ctx.fillStyle='#b3eeff';
  ctx.fillRect(px,py,1+a*1.7,1+a*1.7);
 }
 ctx.restore();
}
function step(){frameIndex=(frameIndex+1)%285}
draw();if(!location.search.includes('capture')){
 let start=performance.now();function tick(now){frameIndex=Math.floor((now-start)*.03)%285;draw();requestAnimationFrame(tick)}requestAnimationFrame(tick)
}
