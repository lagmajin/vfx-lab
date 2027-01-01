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
 vec3 dir=reflect(-v,n);
 float fres=pow(1.-abs(dot(n,v)),2.);
 float light=pow(max(0.,dot(dir,normalize(vec3(-.4,.33,.9)))),16.);
 float stripe=smoothstep(.77,1.,sin(10.*dir.x+4.*dir.y+f*1.6));
 float edge=1.-abs(normalize(cross(dFdx(pos),dFdy(pos))).z);
 if(edge>.5 && t<1.66+.083*length(p) && abs(p.x)<3.999 && abs(p.y)<2.299) discard;
 vec3 col=vec3(.018,.065,.135)+vec3(.022,.09,.14)*f+light*vec3(.1,.24,.28);
 col+=vec3(.3,.62,.73)*(ice*(.14+.17*f*f+dend*.84)+.23*stripe+.64*edge);
 col+=vec3(.34,.93,1.)*(.58*rim+.65*fres+light*edge);
 col+=vec3(.12,.29,.47)*exp(-length(p)*.76)*ice;
 col+=vec3(.94,1.,1.)*exp(-abs(t-2.07)*14.-length(p)*.75);
 gl_FragColor=vec4(col,.36+ice*.54);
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
 updateField(Math.min(119,frameIndex));
 const tick=Math.max(0,frameIndex-75);
 const t=clock.value=tick/30;
 const travel=frameIndex/30;
 camera.position.set(2.35*Math.cos(travel*.73),.44+.33*Math.sin(travel),8.8+1.12*Math.cos(travel*1.15));camera.lookAt(0,-.2,0);
 for(const {m,line,data,delay} of bodies){
  const k=tick*6;m.position.fromArray(data,k);m.rotation.set(...data.slice(k+3,k+6));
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
  const py=blast?360+Math.sin(b)*u*(80+a*510)+u*u*140:(y+55*travel*a)%720;
  ctx.globalAlpha=blast?.85*Math.exp(-u*1.75):a*.32;ctx.fillStyle='#b3eeff';
  ctx.fillRect(px,py,1+a*1.7,1+a*1.7);
 }
 ctx.restore();
}
function step(){frameIndex=(frameIndex+1)%225}
draw();if(!location.search.includes('capture')){
 let start=performance.now();function tick(now){frameIndex=Math.floor((now-start)*.03)%225;draw();requestAnimationFrame(tick)}requestAnimationFrame(tick)
}
