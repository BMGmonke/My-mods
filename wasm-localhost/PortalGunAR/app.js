import * as THREE from 'https://cdn.jsdelivr.net/npm/three@0.161.0/build/three.module.js';

const $=id=>document.getElementById(id);
const viewport=$('viewport'), status=$('status'), message=$('message');
let renderer,scene,camera,session,hitSource,reticle,scanOn=true,selected='blue',frameNo=0,preview=false;
let pointGeometry,pointMaterial,pointsObject,pointPositions=[],pointHash=new Map(),portals={blue:null,orange:null},portalMeshes={},portalTargets={},cube=null,cubeVelocity=new THREE.Vector3(),cubeHeld=false,lastCubePos=null,depthAvailable=false;
const tmpV=new THREE.Vector3(),tmpV2=new THREE.Vector3(),tmpM=new THREE.Matrix4(),tmpM2=new THREE.Matrix4(),tmpQ=new THREE.Quaternion();
const CELL=.12, MAX_POINTS=18000;

function setStatus(s,live=false){status.querySelector('span').textContent=s;status.classList.toggle('live',live)}
function hint(s){$('hint').textContent=s}
function initScene(){
  if(renderer)return;
  renderer=new THREE.WebGLRenderer({antialias:true,alpha:true,powerPreference:'high-performance'});
  renderer.setPixelRatio(Math.min(devicePixelRatio,1.7));renderer.setSize(viewport.clientWidth,viewport.clientHeight);renderer.xr.enabled=true;renderer.outputColorSpace=THREE.SRGBColorSpace;
  renderer.domElement.id='scene';viewport.prepend(renderer.domElement);
  scene=new THREE.Scene();scene.background=null;
  camera=new THREE.PerspectiveCamera(70,viewport.clientWidth/viewport.clientHeight,.03,40);
  scene.add(new THREE.HemisphereLight(0xb8dcff,0x27313d,2));
  const light=new THREE.DirectionalLight(0xffffff,1.5);light.position.set(1,3,2);scene.add(light);
  pointGeometry=new THREE.BufferGeometry();pointGeometry.setAttribute('position',new THREE.Float32BufferAttribute([],3));
  pointMaterial=new THREE.PointsMaterial({color:0x9dc9dc,size:.018,sizeAttenuation:true,transparent:true,opacity:.72});
  pointsObject=new THREE.Points(pointGeometry,pointMaterial);scene.add(pointsObject);
  reticle=new THREE.Mesh(new THREE.RingGeometry(.055,.075,32),new THREE.MeshBasicMaterial({color:0x72e3ff,side:THREE.DoubleSide}));
  reticle.matrixAutoUpdate=false;reticle.visible=false;scene.add(reticle);
  window.addEventListener('resize',resize);
  renderer.setAnimationLoop(render);
}
function resize(){if(!renderer)return;const w=viewport.clientWidth,h=viewport.clientHeight;renderer.setSize(w,h);camera.aspect=w/h;camera.updateProjectionMatrix()}
function keyFor(v){return Math.floor(v.x/CELL)+','+Math.floor(v.y/CELL)+','+Math.floor(v.z/CELL)}
function addDepthSamples(frame,view){
  if(!scanOn)return;
  let info;try{info=frame.getDepthInformation(view)}catch(e){return}
  if(!info||!info.getDepthInMeters)return;
  depthAvailable=true;$('depth-state').textContent='ACTIVE';
  const w=info.width,h=info.height,step=Math.max(5,Math.floor(Math.max(w,h)/48));
  const invProj=new THREE.Matrix4().fromArray(view.projectionMatrix).invert();
  const viewToWorld=new THREE.Matrix4().fromArray(view.transform.matrix);
  const p=new THREE.Vector3();
  for(let y=step;y<h;y+=step)for(let x=step;x<w;x+=step){
    const d=info.getDepthInMeters(x,y);if(!d||d<.15||d>7)continue;
    const nx=(x/w)*2-1,ny=1-(y/h)*2;
    p.set(nx,ny,1).applyMatrix4(invProj);
    p.multiplyScalar(d/Math.max(.0001,-p.z));
    p.applyMatrix4(viewToWorld);
    const k=keyFor(p);if(pointHash.has(k))continue;
    pointHash.set(k,pointPositions.length/3);pointPositions.push(p.x,p.y,p.z);
    if(pointPositions.length/3>=MAX_POINTS)break;
  }
  if(frameNo%12===0)refreshPoints();
}
function refreshPoints(){
  pointGeometry.dispose();pointGeometry=new THREE.BufferGeometry();pointGeometry.setAttribute('position',new THREE.Float32BufferAttribute(pointPositions,3));pointGeometry.computeBoundingSphere();pointsObject.geometry=pointGeometry;
  $('point-count').textContent=String(pointPositions.length/3);
}
function clearScan(){pointPositions=[];pointHash.clear();refreshPoints();$('point-count').textContent='0';hint('Scan cleared. Move slowly to map surfaces again.')}
function makePortal(color){
  const group=new THREE.Group();
  const frame=new THREE.Mesh(new THREE.TorusGeometry(.39,.035,10,48),new THREE.MeshStandardMaterial({color,emissive:color,emissiveIntensity:1.4,metalness:.5,roughness:.25}));
  frame.scale.y=1.65;group.add(frame);
  const target=new THREE.WebGLRenderTarget(512,768,{depthBuffer:true});
  const surface=new THREE.Mesh(new THREE.PlaneGeometry(.72,1.25),new THREE.MeshBasicMaterial({map:target.texture,side:THREE.DoubleSide}));
  surface.position.z=-.008;group.add(surface);
  group.userData={target,surface};scene.add(group);return group;
}
function shoot(){
  if(!reticle?.visible){hint('Aim at a detected wall, floor, or other surface first.');return}
  const group=portals[selected]||makePortal(selected==='blue'?0x168eff:0xff8a27);portals[selected]=group;
  group.matrix.copy(reticle.matrix);group.matrix.decompose(group.position,group.quaternion,group.scale);group.scale.set(1,1,1);
  portalTargets[selected]=group.userData.target;
  hint((selected==='blue'?'Blue':'Orange')+' portal placed. Select the other color and shoot again.');
}
function spawnCube(){
  if(cube)scene.remove(cube);
  cube=new THREE.Mesh(new THREE.BoxGeometry(.18,.18,.18),new THREE.MeshStandardMaterial({color:0xd7e0e9,metalness:.15,roughness:.32}));
  const activeCamera=renderer.xr.isPresenting?renderer.xr.getCamera(camera).cameras[0]:camera;activeCamera.getWorldPosition(tmpV);activeCamera.getWorldQuaternion(tmpQ);cube.position.copy(tmpV).add(new THREE.Vector3(0,0,-.8).applyQuaternion(tmpQ));
  cubeVelocity.set(0,0,0);scene.add(cube);lastCubePos=cube.position.clone();hint('Cube spawned. Drag it in preview, or tap it in AR to grab/release.');
}
function portalTransform(from,to){
  const a=from.matrixWorld.clone(),b=to.matrixWorld.clone();
  return b.multiply(new THREE.Matrix4().makeRotationY(Math.PI)).multiply(a.invert());
}
function signedDistance(obj,point){return point.clone().sub(obj.position).applyQuaternion(obj.quaternion.clone().invert()).z}
function insidePortal(obj,p){const q=p.clone().sub(obj.position).applyQuaternion(obj.quaternion.clone().invert());return Math.abs(q.x)<.34&&Math.abs(q.y)<.58}
function checkPortalCrossing(oldPos,newPos){
  const a=portals.blue,b=portals.orange;if(!a||!b)return;
  for(const [src,dst] of [[a,b],[b,a]]){
    const d0=signedDistance(src,oldPos),d1=signedDistance(src,newPos);
    if(d0>0&&d1<=0&&insidePortal(src,newPos)){
      const m=portalTransform(src,dst);newPos.applyMatrix4(m);cubeVelocity.applyQuaternion(tmpQ.setFromRotationMatrix(m));
      newPos.add(dst.getWorldDirection(tmpV).multiplyScalar(.12));break;
    }
  }
}
function collideCube(){
  if(!cube||pointPositions.length<3)return;
  const p=cube.position,r=.105;let best=Infinity,nx=0,ny=0,nz=0;
  const cx=Math.floor(p.x/CELL),cy=Math.floor(p.y/CELL),cz=Math.floor(p.z/CELL);
  for(let x=cx-2;x<=cx+2;x++)for(let y=cy-2;y<=cy+2;y++)for(let z=cz-2;z<=cz+2;z++){
    const idx=pointHash.get(x+','+y+','+z);if(idx===undefined)continue;
    const i=idx*3,dx=p.x-pointPositions[i],dy=p.y-pointPositions[i+1],dz=p.z-pointPositions[i+2],d=dx*dx+dy*dy+dz*dz;
    if(d<best){best=d;nx=dx;ny=dy;nz=dz}
  }
  if(best<r*r&&best>1e-8){const len=Math.sqrt(best),normal=new THREE.Vector3(nx/len,ny/len,nz/len);p.addScaledVector(normal,r-len);const vn=cubeVelocity.dot(normal);if(vn<0)cubeVelocity.addScaledVector(normal,-1.45*vn)}
}
function updateCube(dt){
  if(!cube||cubeHeld)return;
  const old=cube.position.clone();cubeVelocity.y-=2.2*dt;cube.position.addScaledVector(cubeVelocity,dt);checkPortalCrossing(old,cube.position);collideCube();cube.rotation.x+=cubeVelocity.z*dt;cube.rotation.z-=cubeVelocity.x*dt;cubeVelocity.multiplyScalar(Math.pow(.995,dt*60));lastCubePos.copy(cube.position);
}
function updatePortalViews(xrCamera){
  if(!portals.blue||!portals.orange)return;
  const views=xrCamera.isArrayCamera?xrCamera.cameras:[xrCamera];const view=views[0];if(!view)return;
  for(const [name,other] of [['blue','orange'],['orange','blue']]){
    const src=portals[name],dst=portals[other];src.updateMatrixWorld(true);dst.updateMatrixWorld(true);
    const transform=portalTransform(src,dst);const virtual=new THREE.PerspectiveCamera();
    virtual.projectionMatrix.copy(view.projectionMatrix);virtual.projectionMatrixInverse.copy(view.projectionMatrixInverse);
    virtual.matrixAutoUpdate=false;virtual.matrixWorld.multiplyMatrices(transform,view.matrixWorld);virtual.matrixWorldInverse.copy(virtual.matrixWorld).invert();
    const visA=portals.blue.visible,visB=portals.orange.visible;portals.blue.visible=false;portals.orange.visible=false;
    renderer.setRenderTarget(src.userData.target);renderer.clear();renderer.render(scene,virtual);
    renderer.setRenderTarget(null);portals.blue.visible=visA;portals.orange.visible=visB;
  }
}
function render(_,frame){
  const dt=Math.min(.04,renderer.info.render.frame?1/60:1/60);frameNo++;
  if(frame&&session){
    const pose=frame.getViewerPose(referenceSpace);
    if(pose){
      const view=pose.views[0];addDepthSamples(frame,view);
      if(hitSource){const hits=frame.getHitTestResults(hitSource);if(hits.length){const hit=hits[0].getPose(referenceSpace);reticle.visible=true;reticle.matrix.fromArray(hit.transform.matrix)}else reticle.visible=false}
    }
  }
  if(cubeHeld&&heldInput&&frame){const hp=frame.getPose(heldInput.targetRaySpace,referenceSpace);if(hp){const hm=new THREE.Matrix4().fromArray(hp.transform.matrix);const hpos=new THREE.Vector3().setFromMatrixPosition(hm);const hdir=new THREE.Vector3(0,0,-1).applyMatrix4(hm).sub(hpos).normalize();cube.position.copy(hpos).addScaledVector(hdir,.42);heldDirection.copy(hdir);cubeVelocity.set(0,0,0)}}\n  if(cube&&!cubeHeld)updateCube(dt);
  const xrCam=renderer.xr.getCamera(camera);if(portals.blue&&portals.orange&&xrCam)updatePortalViews(xrCam);
  renderer.render(scene,camera);
}
let referenceSpace=null,heldInput=null;const heldDirection=new THREE.Vector3(0,0,-1);
async function enterAR(){
  if(!navigator.xr){hint('WebXR is not available in this browser. Try current Chrome on an ARCore-supported Android device.');return}
  try{
    const supported=await navigator.xr.isSessionSupported('immersive-ar');if(!supported)throw new Error('immersive-ar is not supported here');
    const init={requiredFeatures:['hit-test'],optionalFeatures:['dom-overlay','depth-sensing'],domOverlay:{root:document.body},depthSensing:{usagePreference:['cpu-optimized','gpu-optimized'],dataFormatPreference:['luminance-alpha','float32']}};
    session=await navigator.xr.requestSession('immersive-ar',init);initScene();await renderer.xr.setSession(session);
    referenceSpace=await session.requestReferenceSpace('local');const viewer=await session.requestReferenceSpace('viewer');hitSource=await session.requestHitTestSource({space:viewer});
    session.addEventListener('selectstart',e=>{if(cube&&!cubeHeld){cubeHeld=true;heldInput=e.inputSource}});\n    session.addEventListener('selectend',e=>{if(cubeHeld&&heldInput===e.inputSource){cubeHeld=false;cubeVelocity.copy(heldDirection).multiplyScalar(2.3);heldInput=null}});\n    session.addEventListener('end',()=>{session=null;heldInput=null;cubeHeld=false;hitSource=null;reticle.visible=false;setStatus('STANDBY');message.style.display='block';viewport.classList.remove('preview');$('reticle').style.display='none'});
    message.style.display='none';viewport.classList.remove('preview');setStatus('AR LINK ACTIVE',true);$('reticle').style.display='block';hint('Move slowly to scan. Aim at a surface and tap SHOOT.');
  }catch(e){console.error(e);hint('Could not start AR: '+e.message);setStatus('AR UNAVAILABLE')}
}
function startPreview(){
  initScene();preview=true;viewport.classList.add('preview');message.style.display='none';setStatus('DESKTOP PREVIEW',true);hint('Preview mode: drag to orbit, click a surface to place the selected portal.');
  camera.position.set(0,1.5,3.5);camera.lookAt(0,1,0);
  const floor=new THREE.GridHelper(6,30,0x39718a,0x20384b);floor.position.y=0;scene.add(floor);
  for(let x=-2;x<=2;x+=4){const wall=new THREE.Mesh(new THREE.PlaneGeometry(4,2.8),new THREE.MeshStandardMaterial({color:0x253747,side:THREE.DoubleSide,roughness:1}));wall.position.set(x,1.4,-1.8);if(x<0)wall.rotation.y=Math.PI/2;scene.add(wall)}
  for(let i=0;i<500;i++){const x=(Math.random()-.5)*4,y=Math.random()*2.7,z=-1.8+(Math.random()-.5)*3;pointPositions.push(x,y,z)}refreshPoints();
  renderer.domElement.addEventListener('pointerdown',e=>{if(!preview)return;const rect=renderer.domElement.getBoundingClientRect();const mouse=new THREE.Vector2((e.clientX-rect.left)/rect.width*2-1,-(e.clientY-rect.top)/rect.height*2+1);const ray=new THREE.Raycaster();ray.setFromCamera(mouse,camera);const hits=ray.intersectObjects(scene.children,true);if(hits.length){reticle.position.copy(hits[0].point);reticle.quaternion.setFromUnitVectors(new THREE.Vector3(0,0,1),hits[0].face.normal.clone().transformDirection(hits[0].object.matrixWorld));reticle.visible=true;shoot() }});
  let down=false,lastX=0,lastY=0;renderer.domElement.addEventListener('pointermove',e=>{if(!down)return;camera.position.x-=(e.clientX-lastX)*.006;camera.position.y+=(e.clientY-lastY)*.006;camera.lookAt(0,1,0);lastX=e.clientX;lastY=e.clientY});renderer.domElement.addEventListener('pointerdown',e=>{down=true;lastX=e.clientX;lastY=e.clientY});window.addEventListener('pointerup',()=>down=false);
}
$('enter').addEventListener('click',enterAR);$('preview').addEventListener('click',startPreview);
$('select-blue').addEventListener('click',()=>{selected='blue';$('select-blue').classList.add('selected');$('select-orange').classList.remove('selected');hint('Blue portal selected. Aim and shoot.')});
$('select-orange').addEventListener('click',()=>{selected='orange';$('select-orange').classList.add('selected');$('select-blue').classList.remove('selected');hint('Orange portal selected. Aim and shoot.')});
$('shoot').addEventListener('click',shoot);$('spawn').addEventListener('click',spawnCube);
$('scan').addEventListener('click',()=>{scanOn=!scanOn;$('scan').textContent='▦ SCAN: '+(scanOn?'ON':'OFF');hint(scanOn?'Room scanning enabled.':'Room scanning paused.')});
$('clear').addEventListener('click',clearScan);
$('exit').addEventListener('click',()=>{if(session)session.end();else{message.style.display='block';viewport.classList.remove('preview');setStatus('STANDBY')}});
if(navigator.xr)navigator.xr.isSessionSupported('immersive-ar').then(ok=>$('compat').textContent=ok?'Immersive AR detected. Depth support depends on device/browser.':'WebXR AR not detected. Desktop preview is available.').catch(()=>$('compat').textContent='WebXR support could not be checked.');
else $('compat').textContent='WebXR unavailable here. Use desktop preview or a supported Android browser.';

