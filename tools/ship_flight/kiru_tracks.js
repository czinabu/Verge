// Runs Kiru Gate's own flight code (js/update/flight.js and js/openflight.js)
// through a set of manoeuvres and writes how it flew: the tracks our port,
// `ShipFlight`, is held to (tests/ship_flight_tests.gd).
//
//   node tools/ship_flight/kiru_tracks.js <kiru-gate checkout> > tests/data/kiru_tracks.json
//
// Each row, every half second: time, speed, x, y, z, degrees the path is off
// the nose, throttle.
const fs=require('fs'),vm=require('vm'),R=process.argv[2].replace(/\/?$/,'/');
const box={console,Math,performance:{now:()=>0}};box.window=box.self=box;box.globalThis=box;
const stub=()=>new Proxy(function(){}, {get:(t,k)=>k===Symbol.toPrimitive?()=>0:stub(),apply:()=>stub(),set:()=>true,construct:()=>stub()});
box.document=stub();box.addEventListener=()=>{};box.navigator={userAgent:''};box.localStorage={getItem:()=>null,setItem(){}};
box.matchMedia=()=>({matches:false});vm.createContext(box);
const rd=f=>fs.readFileSync(R+f,'utf8').replace(/^"use strict";/,'');
let src='';
src+=rd('js/config.js')+'\n'+rd('js/data/ships.js')+'\n';
src+=`
const ship=new THREE.Object3D(),tmp=new THREE.Vector3(),tmp2=new THREE.Vector3(),sv0=new THREE.Vector3(),eul=new THREE.Euler();
const curShip=Object.assign({},SHIPS[0],{shieldRegenMul:1});
const ARENA_R=1e6,SCHOOL_R=1e6;const S={};let fighters=[],bombers=[];const SHIP_R=2.6,arenaHitCol={obj:null};
const SETTINGS={mouseCenter:'never',bank:false},touchSteer=false,padHeld={},padFly={x:0,thr:0},arenaDomeMat=null;
const warn={style:{}};const pwr=()=>1,pwrFrame=()=>{},burnOn=()=>false,sfx=()=>{},addKick=()=>{},ctlTag=()=>'',stageHush=()=>0,autopilotSteer=()=>{};
const bankOn=()=>{},bankOff=()=>{};let sdf=()=>1e9;const arenaSdf=(p,l)=>Math.min(l,sdf(p));
const aimScore=(E,d,c)=>d*(1+AIM.off*Math.acos(Math.min(1,c)))*(E===S.leadTarget?AIM.keep:1);
`+rd('js/update/flight.js')+'\n'+rd('js/openflight.js')+`
function setCruise(on){S.cruise=on;if(on){tmp.set(0,0,-1).applyQuaternion(ship.quaternion);S.throttle=Math.max(-.35,Math.min(1,S.vel.dot(tmp)/(MAX_SPD*curShip.spdMul)));}}
globalThis.fly=function(secs,start,drive,o={}){
  Object.assign(S,{model:o.model||'arcade',keys:{},cursor:{x:0,y:0},turnX:0,turnY:0,zoomK:0,vel:new THREE.Vector3(0,0,-start),throttle:o.thr??start/190,cruise:false,boost:false,boostE:100,boostLock:false,drift:false,drifts:0,snapT:0,sideX:0,sideY:0,hardT:0,braked:false,buffT:0,padT:0,burnShT:0,hull:100,shield:100,lastHit:0,time:0,mode:'play',target:null,leadTarget:null,sector:'arena'});
  ship.position.set(0,0,0);ship.quaternion.identity();fighters=o.foes?o.foes(THREE):[];sdf=o.sdf||(()=>1e9);
  const fr={dt:1/60,arcade:S.model==='arcade',arena:true,prevP:new THREE.Vector3()},n=Math.round(secs*60),out=[];
  for(let i=0;i<n;i++){drive(S,i/60,fighters,setCruise,i);for(const F of fighters)F.mesh.position.addScaledVector(F.wvel,1/60);updateFlight(fr);
    if((i+1)%30===0||i===n-1){const f=new THREE.Vector3(0,0,-1).applyQuaternion(ship.quaternion);out.push([+((i+1)/60).toFixed(3),+S.vel.length().toFixed(2),...ship.position.toArray().map(x=>+x.toFixed(2)),+(f.angleTo(S.vel)*57.29578).toFixed(2),+S.throttle.toFixed(3)]);}}
  return out;};
`;
vm.runInContext(fs.readFileSync(R+'vendor/three.min.js','utf8'),box);
vm.runInContext(src,box);
const K=(S,...k)=>{S.keys={};for(const x of k)S.keys[x]=true;};
const cases={
 hands_off:()=>box.fly(4,0,S=>K(S)),
 full_turn:()=>box.fly(4,190,(S)=>{K(S,'KeyW');S.cursor.x=1;}),
 hard_turn_held:()=>box.fly(9,190,(S)=>{K(S,'KeyW');S.cursor.x=1;}),
 diagonal:()=>box.fly(3,190,(S)=>{K(S,'KeyW');S.cursor.x=1;S.cursor.y=-1;}),
 ease_out:()=>box.fly(4,190,(S,t)=>{K(S,'KeyW');S.cursor.x=t<1.5?1:t<1.7?.25:0;}),
 strafe:()=>box.fly(3,95,(S,t)=>{K(S,...(t<1.5?['KeyD','Space']:[]));}),
 drift:()=>box.fly(3,190,(S,t)=>{K(S,'KeyW',...(t<1.1?['KeyF']:[]));S.cursor.x=t<1.1?1:0;}),
 boost:()=>box.fly(5,0,(S)=>{K(S,'KeyW','ShiftLeft');}),
 brake:()=>box.fly(5,190,(S,t)=>{K(S,...(t<.1?['KeyX']:t>3?['KeyW']:[]));}),
 cruise_turn:()=>box.fly(4,120,(S,t,F,c,i)=>{K(S);if(i===0)c(true);S.cursor.x=t<2?1:0;}),
 match:()=>box.fly(6,190,(S)=>K(S),{foes:T=>[{mesh:{position:new T.Vector3(0,0,-300)},wvel:new T.Vector3(0,0,-60)}]}),
 close_in:()=>box.fly(8,190,(S)=>K(S,'KeyW'),{foes:T=>[{mesh:{position:new T.Vector3(0,0,-450)},wvel:new T.Vector3(0,0,-60)}]}),
 newtonian:()=>box.fly(4,100,(S,t)=>{K(S,...(t<1?['KeyW']:t<2?['KeyD']:t>3?['KeyX']:[]));S.cursor.x=t<2?.5:0;},{model:'realistic'}),
};
const res={};for(const k in cases){res[k]=cases[k]();}
process.stdout.write('{\n'+Object.keys(res).map(k=>JSON.stringify(k)+': '+JSON.stringify(res[k])).join(',\n')+'\n}\n');
