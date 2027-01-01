const T=THREE,V=T.Vector3,canvas=document.querySelector('canvas'),capture=location.search.includes('capture');
const r=new T.WebGLRenderer({canvas,preserveDrawingBuffer:capture});
r.setSize(1280,720,false);
const scene=new T.Scene(),cam=new T.PerspectiveCamera(37,16/9,6,4800);
scene.background=new T.Color(0x091e22);scene.fog=new T.FogExp2(0x133437,.00046);
let seed=141;
function rand(){seed=16807*seed%2147483647;return seed/2147483647}
const {sin,cos,PI}=Math;
function world(x,y,z){return new V(x,-y,z)}
const A=world(268,90,295),B=world(-302,-73,-358);
const mat=(color,roughness=.4,metalness=.62)=>new T.MeshStandardMaterial({color,roughness,metalness});
const dark=mat(0x283039),steel=mat(0x759194,.31),copper=mat(0xaa5b2d,.35),stone=mat(0x333d3d,.91,.08),ceramic=mat(0x8e9992,.24,.12);
const neon=c=>new T.MeshBasicMaterial({color:new T.Color(c).multiplyScalar(1.3)});
const amber=neon(0xff972e),ice=neon(0x9fffed),blue=neon(0x346ccf);
const box=new T.BoxGeometry(),rod=new T.CylinderGeometry(1,1,1,20),Y=new V(0,1,0);
const batches=new Map();
function add(g,m,p,s,q=new T.Quaternion()){
  const key=g.id+'-'+m.id;
  if(!batches.has(key))batches.set(key,{g,m,list:[]});
  batches.get(key).list.push(new T.Matrix4().compose(p,q,s));
}
function block(m,x,y,z,w,h,d){add(box,m,new V(x,y,z),new V(w,h,d))}
function tube(m,a,b,w){
 const vec=b.clone().sub(a);add(rod,m,a.clone().lerp(b,.5),new V(w,vec.length(),w),new T.Quaternion().setFromUnitVectors(Y,vec.normalize()))
}
function pipe(m,x,y,z,X,H,Z,w){tube(m,new V(x,y,z),new V(X,H,Z),w)}
const texels=new Uint8Array(512*512*4),rough=texels.slice();
for(let j=0;j<512;j++)for(let i=0;i<512;i++){
 const n=4*(j*512+i),wave=sin(i*.04+sin(j*.03))*sin(j*.064+cos(i*.07)),g=rand()-.5;
 texels.set([128+g*13+wave*7,128+g*9+sin(j*.13+wave)*8,250,255],n);
 rough.set([255,52+g*48+wave*39,255,255],n)
}
function texture(data){
 const m=new T.DataTexture(data,512,512);m.wrapS=m.wrapT=T.RepeatWrapping;m.repeat.set(6,6);m.magFilter=T.LinearFilter;m.minFilter=T.LinearMipmapLinearFilter;m.generateMipmaps=true;m.needsUpdate=true;return m
}
const wet=mat(0x465355,1,.48);wet.normalMap=texture(texels);wet.roughnessMap=texture(rough);
block(wet,0,-268,-410,3600,16,3600);
for(let i=-6;i<7;i++){
 const x=i*245;
 block(stone,x,220,-1480,242,1200,120);
 block(dark,x,130,-1390,200,760,80);
 for(let j=0;j<21;j++)block(steel,x,130+j*14,-1346,165,3,8);
 block(steel,x-113,240,-1320,10,1100,20);
 for(let j=0;j<4;j++)block(i%3?ice:amber,x-60+j*39,508,-1314,23,9,9);
 block(dark,x,-257,-650,3,5,2950);
}
for(let i=0;i<15;i++)block(dark,0,-257,810-i*158,2400,4,3);
for(const side of [-1,1]){
 const x=side*845;
 block(stone,x+side*185,210,-220,80,1120,2600);
 for(let i=0;i<8;i++){
  const z=765-i*288;
  block(dark,x,260,z,144,1130,91);
  block(steel,x-side*76,215,z,10,925,24);
  pipe(dark,x,225,z,x*.65,536,z,52);
  pipe(steel,x,213,z+42,x*.65,524,z+42,8);
  block(dark,0,556,z,1720,72,102);
  block(ice,0,515,z,386,6,32);
  block(amber,x-side*89,75,z,8,136,16);
  for(let j=0;j<5;j++){
   const y=-148+j*48;
   pipe(j===1?copper:steel,x-side*38,y,z,x-side*38,y,z-288,16);
   pipe(dark,x-side*38,y,z-5,x-side*38,y,z+6,21)
  }
 }
 for(let j=0;j<6;j++)pipe(j%2?steel:copper,side*(280+j*60),480,970,side*(280+j*60),480,-1410,22);
 for(let i=0;i<45;i++)block(copper,side*573,-255,750-i*43,26,3,23);
}
for(let j=0;j<9;j++){
 const x=-810+j*203;
 pipe(j%2?copper:steel,x,-245,-1020,x,512,-1020,30);
 for(let i=0;i<5;i++)pipe(dark,x,-190+i*156,-1020,x,-174+i*156,-1020,36)
}
function machine(center,axis,radius){
 const U=axis.clone().normalize(),R=Y.clone().cross(U).normalize(),H=U.clone().cross(R);
 const at=(s,u=0,v=0)=>center.clone().addScaledVector(U,s).addScaledVector(R,u).addScaledVector(H,v);
 const band=(m,l,h,w)=>tube(m,at(l),at(h),w*radius);
 band(dark,-224,-56,.80);band(steel,-95,-84,1.19);band(copper,-83,-73,1.12);band(dark,-71,-29,1);
 band(steel,-28,-23,.94);band(dark,-22,-12,.88);band(copper,-11,-6,.59);band(ceramic,-5,0,.43);band(dark,0,4,.32);band(steel,4,14,.26);band(dark,14,16,.21);
 for(let i=0;i<10;i++)band(i%2?steel:copper,-221+i*12,-217+i*12,.99);
 for(let j=0;j<28;j++){
  const a=j*PI/14,u=radius*cos(a),v=radius*sin(a);
  tube(steel,at(-80,u,v),at(-19,u,v),radius*.064);
  tube(j%4?dark:ice,at(-16,.76*u,.76*v),at(-8,.76*u,.76*v),radius*.065);
  tube(copper,at(-6,.54*u,.54*v),at(6,.54*u,.54*v),radius*.023);
  if(j%4===0)tube(dark,at(-216,1.06*u,1.06*v),at(-86,1.06*u,1.06*v),radius*.085)
 }
 for(let i of [-1,1]){
  const base=at(-126,i*radius*.8);base.y=-251;
  tube(dark,base,at(-124,i*radius*.55),radius*.25);
  tube(steel,base.clone().add(new V(8,0,14)),at(-65,i*radius*.52),radius*.09);
  block(dark,base.x,-246,base.z,radius*.95,24,radius*1.9)
 }
}
machine(new V(416,42,148),new V(-.93,.08,.44),156);
// Insulated power lines, clamp strips and return pipes.
for(let j=0;j<9;j++){
  const left=j<6;
  const z=-760+100*j,side=left?-1:1;
  const curve=t=>new V(side*(820-520*t),464-155*sin(PI*t)*(1.1+.39*sin(14*j))+11*j,z-180*t);
  for(let i=0;i<24;i++)tube(dark,curve(i/24),curve((i+1)/24),3+j%3)
}
for(const side of [-1,1]){
 for(let j=0;j<5;j++){
   const x=side*(575+53*j);
   pipe(j%2?dark:steel,x,-243,640,x,-243,-880,12);
   for(let k=0;k<9;k++)pipe(copper,x,-243,630-k*165,x,-243,624-k*165,15)
 }
}
for(let k=0;k<24;k++){
  const x=-565+rand()*1100;
  block(dark,x,-256,-690+rand()*1080,5+rand()*15,rand()*5+1,5+rand()*16)
}

for(let i=-1;i<=1;i++){
  const x=365+i*46;
  pipe(dark,x,-42,158,x-42,-246,246,16);
  pipe(steel,x,-42,158,x-23,-158,208,8)
}
for(let i=0;i<4;i++){
 const z=-68-i*36;
 pipe(steel,538,-220,z,538,254,z,14);
 pipe(copper,538,254,z,398,250,z,13);
}
block(dark,457,-222,71,264,53,231);
// x = 39..41, z = 16..28, y = 1..18 in the pressure grid.
block(steel,216,-101,-80,54,324,234);
for(let z=-176;z<30;z+=48){
 block(dark,187,-101,z,7,304,36);
 block(copper,182,-86,z,4,252,6)
}
for(let y=-237;y<60;y+=88){
 block(dark,216,y,-80,62,14,242);
 block(copper,216,y,43,45,5,4)
}
block(dark,216,61,-80,62,8,244);
block(amber,216,38,40,29,5,4);
for(const {g,m,list} of batches.values()){
 const mesh=new T.InstancedMesh(g,m,list.length);list.forEach((v,i)=>mesh.setMatrixAt(i,v));scene.add(mesh)
}
scene.add(new T.HemisphereLight(0x9aeaff,0x393244,1.23));
function lamp(hex,p,power,reach){
 const l=new T.PointLight(hex,power,reach,2);l.position.copy(p);scene.add(l);return l
}
lamp(0xaaffef,new V(0,422,-440),330000,1470);
lamp(0xff792e,new V(630,138,-530),275000,1280);
lamp(0x5afad4,new V(-620,120,-850),156000,900);
const lights=Array.from({length:7},()=>lamp(0xff8826,A,0,1260));





