const canvas=document.querySelector("canvas"),T=THREE,ctx=canvas.getContext("2d");
const r=new T.WebGLRenderer({antialias:true,alpha:true,preserveDrawingBuffer:true});
r.setSize(1280,720);
const scene=new T.Scene(),camera=new T.PerspectiveCamera(37,16/9,.1,60);
let seed=953;
function rand(){seed=seed*16807%2147483647;return seed/2147483647}
const frost=document.createElement('canvas');frost.width=1280;frost.height=720;
const fc=frost.getContext('2d');
function branch(x,y,a,len,depth){
 let px=x,py=y;
 for(let k=0;k<10;k++){
  const l=len*.1;
  x+=l*Math.cos(a);y+=l*Math.sin(a);
  fc.strokeStyle='rgba(255,255,255,'+(.26+.15*depth)+')';
  fc.lineWidth=.48+depth*.36;fc.beginPath();fc.moveTo(px,py);fc.lineTo(x,y);fc.stroke();
  if(depth>0&&k<8&&k%2===0)for(const s of [-1,1])branch(x,y,a+s*1.047,len*(.4+rand()*.21)*(1-k*.08),depth-1);
  px=x;py=y;
 }
}
for(let i=0;i<90;i++){
 const x=rand()*1280,y=rand()*720,a=rand()*6,l=20+rand()**3*165;
 for(let j=0;j<6;j++)branch(x,y,a+j*1.0472,l,2);
}
for(let j=0;j<6;j++)branch(640,360,.31+j*1.0472,310,3);
const clock={value:0},map={value:new T.CanvasTexture(frost)};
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
uniform float t;
uniform sampler2D frost;
float hash(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
float noise(vec2 p){
 vec2 a=floor(p),b=fract(p);b=b*b*(3.-2.*b);
 return mix(mix(hash(a),hash(a+vec2(1,0)),b.x),mix(hash(a+vec2(0,1)),hash(a+1.),b.x),b.y);
}
void main(){
 vec2 p=pos.xy;
 vec3 n=normalize(norm),v=normalize(cameraPosition-world);
 float dend=texture2D(frost,p/vec2(8.,4.6)+.5).a;
 float f=noise(p*2.)+.55*noise(p*5.)+.26*noise(p*19.)+.17*noise(p*74.);
 float d=length(p)+.62*(f-.9)-.32*dend;
 float ice=smoothstep(-.1,.12,t*3.3-d-.28);
 float rim=exp(-abs(t*3.3-d-.28)*9.);
 vec3 dir=reflect(-v,n);
 float fres=pow(1.-abs(dot(n,v)),2.);
 float light=pow(max(0.,dot(dir,normalize(vec3(-.4,.33,.9)))),16.);
 float stripe=smoothstep(.77,1.,sin(10.*dir.x+4.*dir.y+f*1.6));
 float edge=1.-abs(normalize(cross(dFdx(pos),dFdy(pos))).z);
 if(edge>.5 && t<1.66+.083*length(p) && abs(p.x)<3.999 && abs(p.y)<2.299) discard;
 vec3 col=vec3(.018,.065,.135)+vec3(.025,.16,.22)*f+light*vec3(.1,.24,.28);
 col+=vec3(.3,.62,.73)*(ice*(.09+.24*f*f+dend*1.16)+.35*stripe+.64*edge);
 col+=vec3(.34,.93,1.)*(rim+.65*fres+light*edge);
 col+=vec3(.2,.54,.88)*exp(-length(p)*.76)*ice;
 col+=vec3(.94,1.,1.)*exp(-abs(t-2.07)*14.-length(p)*.75);
 gl_FragColor=vec4(col,.48+ice*.45);
}`;
const bodies=pieces.map(([poly,x,y,data])=>{
 const s=new T.Shape();for(let k=0;k<poly.length;k+=2)s[k?'lineTo':'moveTo'](poly[k],poly[k+1]);s.closePath();
 const g=new T.ExtrudeGeometry(s,{depth:.18,bevelEnabled:false});g.translate(0,0,-.09);
 const m=new T.Mesh(g,new T.ShaderMaterial({vertexShader:vs,fragmentShader:fs,transparent:true,uniforms:{t:clock,frost:map,shift:{value:new T.Vector2(x,y)}}}));
 const line=new T.LineSegments(new T.EdgesGeometry(g),new T.LineBasicMaterial({color:0xc6fbff,transparent:true,blending:T.AdditiveBlending}));
 m.add(line);scene.add(m);return {m,line,data,delay:1.66+.083*Math.hypot(x,y)};
});
const dust=Array.from({length:1800},()=>[rand()*1280,rand()*720,rand(),rand()*6.28]);
let frameIndex=0;
function draw(){
 const t=clock.value=frameIndex/30;
 camera.position.set(2.7*Math.cos(t*.93),.55+.42*Math.sin(t),9.3+.65*Math.cos(t*1.24));camera.lookAt(0,-.2,0);
 for(const {m,line,data,delay} of bodies){
  const k=frameIndex*6;m.position.fromArray(data,k);m.rotation.set(...data.slice(k+3,k+6));
  line.material.opacity=Math.min(.87,Math.max(0,(t-delay)*16))*(t<2.15?1:.67);
  line.visible=t>=delay;
 }
 r.render(scene,camera);
 const bg=ctx.createRadialGradient(640,350,0,640,340,720);
 bg.addColorStop(0,'#197397');bg.addColorStop(.5,'#092c4a');bg.addColorStop(1,'#010411');
 ctx.fillStyle=bg;ctx.fillRect(0,0,1280,720);
 ctx.save();ctx.translate(0,1180);ctx.scale(1,-.85);ctx.globalAlpha=.27;ctx.filter='blur(5px)';ctx.drawImage(r.domElement,0,0);ctx.restore();
 ctx.drawImage(r.domElement,0,0);ctx.save();ctx.globalCompositeOperation='lighter';
 ctx.filter='blur(10px)';ctx.globalAlpha=.14+.64*Math.exp(-Math.abs(t-2.09)*18);ctx.drawImage(r.domElement,0,0);ctx.filter='none';
 for(const [x,y,a,b] of dust){
  const u=Math.max(0,t-2.04),blast=a>.38&&u>0;
  const px=blast?640+Math.cos(b)*u*(80+a*580):x;
  const py=blast?360+Math.sin(b)*u*(80+a*510)+u*u*140:(y+55*t*a)%720;
  ctx.globalAlpha=blast?.85*Math.exp(-u*1.75):a*.32;ctx.fillStyle='#b3eeff';
  ctx.fillRect(px,py,1+a*1.7,1+a*1.7);
 }
 ctx.restore();
}
function step(){frameIndex=(frameIndex+1)%150}
draw();if(!location.search.includes('capture')){
 let start=performance.now();function tick(now){frameIndex=Math.floor((now-start)*.03)%150;draw();requestAnimationFrame(tick)}requestAnimationFrame(tick)
}
