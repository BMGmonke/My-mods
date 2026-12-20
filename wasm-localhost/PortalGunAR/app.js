import * as THREE from 'https://cdn.jsdelivr.net/npm/three@0.161.0/build/three.module.js';

const $ = id => document.getElementById(id);
const ui = { viewport:$('viewport'), message:$('message'), status:$('status'), hint:$('hint'), points:$('point-count'), depth:$('depth-state') };
const MAX_TRIANGLES = 120000;
const BUCKET = 0.35;
let renderer, scene, camera, session, referenceSpace, hitSource, reticle;
let scanEnabled = true, selectedPortal = 'blue', frameNumber = 0, previewMode = false;
let portals = { blue:null, orange:null }, cube = null, cubeVelocity = new THREE.Vector3();
let cubeHeld = false, heldInput = null, heldDirection = new THREE.Vector3(0,0,-1);
let triangles = [], triangleBuckets = new Map(), scanMeshes = [], scanPointCount = 0, currentFrameTriangles = [];
let depthActive = false, planeDetectionActive = false;
const vA = new THREE.Vector3(), vB = new THREE.Vector3(), vC = new THREE.Vector3();
const vD = new THREE.Vector3(), vE = new THREE.Vector3(), vN = new THREE.Vector3();
const qA = new THREE.Quaternion(), mA = new THREE.Matrix4();

function say(text){ ui.hint.textContent = text; }
function status(text,live=false){ ui.status.querySelector('span').textContent=text; ui.status.classList.toggle('live',live); }
function bucketKey(x,y,z){ return Math.floor(x/BUCKET)+','+Math.floor(y/BUCKET)+','+Math.floor(z/BUCKET); }
function init(){
  if(renderer) return;
  renderer = new THREE.WebGLRenderer({alpha:true,antialias:true,powerPreference:'high-performance'});
  renderer.setPixelRatio(Math.min(devicePixelRatio,1.6));
  renderer.setSize(ui.viewport.clientWidth,ui.viewport.clientHeight);
  renderer.xr.enabled = true;
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.domElement.id='scene';
  ui.viewport.prepend(renderer.domElement);
  scene = new THREE.Scene();
  camera = new THREE.PerspectiveCamera(70,ui.viewport.clientWidth/ui.viewport.clientHeight,.025,35);
  scene.add(new THREE.HemisphereLight(0xc9e5ff,0x26303b,2));
  const key = new THREE.DirectionalLight(0xffffff,1.4); key.position.set(2,4,3); scene.add(key);
  reticle = new THREE.Group();
  const ring = new THREE.Mesh(new THREE.RingGeometry(.07,.09,32),new THREE.MeshBasicMaterial({color:0x8beaff,side:THREE.DoubleSide}));
  reticle.add(ring); reticle.visible=false; scene.add(reticle);
  window.addEventListener('resize',resize);
  renderer.setAnimationLoop(render);
}
function resize(){
  if(!renderer)return;
  renderer.setSize(ui.viewport.clientWidth,ui.viewport.clientHeight);
  camera.aspect=ui.viewport.clientWidth/Math.max(1,ui.viewport.clientHeight);
  camera.updateProjectionMatrix();
}
function refreshHud(){
  ui.points.textContent=String(scanPointCount);
  ui.depth.textContent=depthActive?'ACTIVE':(planeDetectionActive?'PLANES':'UNAVAILABLE');
}
function addTriangle(a,b,c){
  if(triangles.length>=MAX_TRIANGLES)return;
  const ab=vA.subVectors(a,b).lengthSq(),bc=vB.subVectors(b,c).lengthSq(),ca=vC.subVectors(c,a).lengthSq();
  if(Math.max(ab,bc,ca)>.075)return;
  const normal=vN.subVectors(b,a).cross(vD.subVectors(c,a));
  if(normal.lengthSq()<1e-8)return;
  normal.normalize();
  const tri={a:a.clone(),b:b.clone(),c:c.clone(),normal:normal.clone()};
  currentFrameTriangles.push(tri);
  const index=triangles.length;triangles.push(tri);
  const minX=Math.floor(Math.min(a.x,b.x,c.x)/BUCKET),maxX=Math.floor(Math.max(a.x,b.x,c.x)/BUCKET);
  const minY=Math.floor(Math.min(a.y,b.y,c.y)/BUCKET),maxY=Math.floor(Math.max(a.y,b.y,c.y)/BUCKET);
  const minZ=Math.floor(Math.min(a.z,b.z,c.z)/BUCKET),maxZ=Math.floor(Math.max(a.z,b.z,c.z)/BUCKET);
  for(let x=minX;x<=maxX;x++)for(let y=minY;y<=maxY;y++)for(let z=minZ;z<=maxZ;z++){
    const k=x+','+y+','+z;let list=triangleBuckets.get(k);if(!list)triangleBuckets.set(k,list=[]);list.push(index);
  }
}
function addDepthMesh(frame,view){
  if(!scanEnabled || frameNumber%5!==0)return;
  let depth;
  try{depth=frame.getDepthInformation(view)}catch(_){return}
  if(!depth || typeof depth.getDepthInMeters!=='function')return;
  depthActive=true;
  currentFrameTriangles=[];
  const width=depth.width,height=depth.height,step=Math.max(5,Math.floor(Math.max(width,height)/56));
  const inverseProjection=new THREE.Matrix4().fromArray(view.projectionMatrix).invert();
  const cameraWorld=new THREE.Matrix4().fromArray(view.transform.matrix);
  const gridW=Math.ceil(width/step),gridH=Math.ceil(height/step),grid=new Array(gridW*gridH);
  const vertices=[];
  for(let gy=0;gy<gridH;gy++)for(let gx=0;gx<gridW;gx++){
    const x=Math.min(width-1,gx*step),y=Math.min(height-1,gy*step);
    const metres=depth.getDepthInMeters(x,y);
    if(!metres||metres<.12||metres>8)continue;
    const nx=(x/width)*2-1,ny=1-(y/height)*2;
    const p=new THREE.Vector3(nx,ny,1).applyMatrix4(inverseProjection);
    p.multiplyScalar(metres/Math.max(1e-5,-p.z)).applyMatrix4(cameraWorld);
    grid[gy*gridW+gx]=p;
    vertices.push(p.x,p.y,p.z);
  }
  const meshPositions=[];
  let frameTriangles=0;
  for(let y=0;y<gridH-1;y++)for(let x=0;x<gridW-1;x++){
    const a=grid[y*gridW+x],b=grid[y*gridW+x+1],c=grid[(y+1)*gridW+x],d=grid[(y+1)*gridW+x+1];
    if(a&&b&&c&&frameTriangles<1800&&a.distanceTo(b)<.32&&a.distanceTo(c)<.32){
      addTriangle(a,c,b);meshPositions.push(a.x,a.y,a.z,c.x,c.y,c.z,b.x,b.y,b.z);frameTriangles++;
    }
    if(b&&c&&d&&frameTriangles<1800&&b.distanceTo(d)<.32&&c.distanceTo(d)<.32){
      addTriangle(b,c,d);meshPositions.push(b.x,b.y,b.z,c.x,c.y,c.z,d.x,d.y,d.z);frameTriangles++;
    }
  }
  if(frameTriangles){
    const geometry=new THREE.BufferGeometry();
    geometry.setAttribute('position',new THREE.Float32BufferAttribute(meshPositions,3));
    geometry.computeVertexNormals();
    const material=new THREE.MeshStandardMaterial({color:0x7297a8,roughness:1,metalness:0,side:THREE.DoubleSide,transparent:true,opacity:.58,wireframe:false});
    const mesh=new THREE.Mesh(geometry,material);mesh.frustumCulled=false;scene.add(mesh);scanMeshes.push({mesh,triangles:currentFrameTriangles.slice()});
    scanPointCount+=vertices.length/3;
    while(scanMeshes.length>70){const old=scanMeshes.shift();scene.remove(old.mesh);old.mesh.geometry.dispose();old.mesh.material.dispose();const removed=new Set(old.triangles);triangles=triangles.filter(t=>!removed.has(t));rebuildBuckets()}
  }
  if(frameNumber%8===0)refreshHud();
}
function rebuildBuckets(){
  triangleBuckets.clear();
  triangles.forEach((t,i)=>{
    const minX=Math.floor(Math.min(t.a.x,t.b.x,t.c.x)/BUCKET),maxX=Math.floor(Math.max(t.a.x,t.b.x,t.c.x)/BUCKET);
    const minY=Math.floor(Math.min(t.a.y,t.b.y,t.c.y)/BUCKET),maxY=Math.floor(Math.max(t.a.y,t.b.y,t.c.y)/BUCKET);
    const minZ=Math.floor(Math.min(t.a.z,t.b.z,t.c.z)/BUCKET),maxZ=Math.floor(Math.max(t.a.z,t.b.z,t.c.z)/BUCKET);
    for(let x=minX;x<=maxX;x++)for(let y=minY;y<=maxY;y++)for(let z=minZ;z<=maxZ;z++){const k=x+','+y+','+z;let a=triangleBuckets.get(k);if(!a)triangleBuckets.set(k,a=[]);a.push(i)}
  });
}
function clearScan(){
  for(const batch of scanMeshes){scene.remove(batch.mesh);batch.mesh.geometry.dispose();batch.mesh.material.dispose()}
  scanMeshes=[];triangles=[];triangleBuckets.clear();scanPointCount=0;refreshHud();say('Room mesh cleared. Slowly scan visible surfaces again.');
}
function makePortal(color){
  const group=new THREE.Group();
  const frame=new THREE.Mesh(new THREE.TorusGeometry(.43,.038,12,56),new THREE.MeshStandardMaterial({color,emissive:color,emissiveIntensity:1.6,metalness:.35,roughness:.25}));
  frame.scale.y=1.7;group.add(frame);
  const target=new THREE.WebGLRenderTarget(640,960,{depthBuffer:true,stencilBuffer:false});
  const aperture=new THREE.Mesh(new THREE.PlaneGeometry(.82,1.42),new THREE.MeshBasicMaterial({map:target.texture,side:THREE.DoubleSide}));
  aperture.position.z=-.012;group.add(aperture);
  group.userData.target=target;
  scene.add(group);
  return group;
}
function shoot(){
  if(!reticle?.visible){say('Aim at a detected wall, floor, or other surface before shooting.');return}
  const portal=portals[selectedPortal]||makePortal(selectedPortal==='blue'?0x168eff:0xff8a27);
  portals[selectedPortal]=portal;
  portal.position.copy(reticle.position);portal.quaternion.copy(reticle.quaternion);portal.scale.set(1,1,1);portal.updateMatrixWorld(true);
  say((selectedPortal==='blue'?'Blue':'Orange')+' portal placed. Select the other color and shoot again.');
}
function portalMap(source,destination){
  source.updateMatrixWorld(true);destination.updateMatrixWorld(true);
  return destination.matrixWorld.clone().multiply(new THREE.Matrix4().makeRotationY(Math.PI)).multiply(source.matrixWorld.clone().invert());
}
function portalCrossing(previous,next){
  const blue=portals.blue,orange=portals.orange;if(!blue||!orange)return;
  for(const [from,to] of [[blue,orange],[orange,blue]]){
    const inv=from.quaternion.clone().invert();
    const localOld=previous.clone().sub(from.position).applyQuaternion(inv);
    const localNew=next.clone().sub(from.position).applyQuaternion(inv);
    if(localOld.z>0&&localNew.z<=0&&Math.abs(localNew.x)<.37&&Math.abs(localNew.y)<.62){
      const mapping=portalMap(from,to),rotation=new THREE.Quaternion().setFromRotationMatrix(mapping);
      next.applyMatrix4(mapping);cubeVelocity.applyQuaternion(rotation);
      const exitNormal=new THREE.Vector3(0,0,1).applyQuaternion(to.quaternion);
      next.addScaledVector(exitNormal,.14);
      break;
    }
  }
}
function closestPointTriangle(p,a,b,c,out){
  const ab=vA.subVectors(b,a),ac=vB.subVectors(c,a),ap=vC.subVectors(p,a);
  const d1=ab.dot(ap),d2=ac.dot(ap);
  if(d1<=0&&d2<=0)return out.copy(a);
  const bp=vD.subVectors(p,b),d3=ab.dot(bp),d4=ac.dot(bp);
  if(d3>=0&&d4<=d3)return out.copy(b);
  const vc=d1*d4-d3*d2;
  if(vc<=0&&d1>=0&&d3<=0)return out.copy(a).addScaledVector(ab,d1/(d1-d3));
  const cp=vE.subVectors(p,c),d5=ab.dot(cp),d6=ac.dot(cp);
  if(d6>=0&&d5<=d6)return out.copy(c);
  const vb=d5*d2-d1*d6;
  if(vb<=0&&d2>=0&&d6<=0)return out.copy(a).addScaledVector(ac,d2/(d2-d6));
  const va=d3*d6-d5*d4;
  if(va<=0&&(d4-d3)>=0&&(d5-d6)>=0)return out.copy(b).addScaledVector(vB.subVectors(c,b),(d4-d3)/((d4-d3)+(d5-d6)));
  const denom=1/(va+vb+vc),v=vb*denom,w=vc*denom;
  return out.copy(a).addScaledVector(ab,v).addScaledVector(ac,w);
}
function collideCube(){
  if(!cube||!triangles.length)return;
  const p=cube.position,r=.105,cx=Math.floor(p.x/BUCKET),cy=Math.floor(p.y/BUCKET),cz=Math.floor(p.z/BUCKET);
  const seen=new Set();let best=r*r,hitPoint=null,hitNormal=null;
  for(let x=cx-1;x<=cx+1;x++)for(let y=cy-1;y<=cy+1;y++)for(let z=cz-1;z<=cz+1;z++){
    const list=triangleBuckets.get(x+','+y+','+z);if(!list)continue;
    for(const index of list){if(seen.has(index))continue;seen.add(index);const t=triangles[index];const q=closestPointTriangle(p,t.a,t.b,t.c,vD);
      const dist=p.distanceToSquared(q);if(dist<best&&dist>1e-10){best=dist;hitPoint=q.clone();hitNormal=t.normal.clone()}}
  }
  if(hitPoint){
    const distance=Math.sqrt(best),normal=p.clone().sub(hitPoint).normalize();
    if(normal.lengthSq()<.5)normal.copy(hitNormal);
    p.addScaledVector(normal,r-distance);
    const speed=cubeVelocity.dot(normal);if(speed<0)cubeVelocity.addScaledVector(normal,-1.65*speed);
  }
}
function spawnCube(){
  if(cube){scene.remove(cube);cube.geometry.dispose();cube.material.dispose()}
  cube=new THREE.Mesh(new THREE.BoxGeometry(.2,.2,.2),new THREE.MeshStandardMaterial({color:0xdce8ef,metalness:.12,roughness:.3}));
  const active=renderer.xr.isPresenting?renderer.xr.getCamera(camera).cameras[0]:camera;
  active.getWorldPosition(vA);active.getWorldQuaternion(qA);
  cube.position.copy(vA).add(new THREE.Vector3(0,0,-.85).applyQuaternion(qA));
  cubeVelocity.set(0,0,0);scene.add(cube);
  say('Cube ready. Use the AR screen tap/trigger to grab it, then release to throw.');
}
function updateCube(dt){
  if(!cube||cubeHeld)return;
  // Substep fast movement so the cube is less likely to tunnel through thin scan surfaces.
  const steps=Math.max(1,Math.min(8,Math.ceil(dt* Math.max(1,cubeVelocity.length())/.035)));
  const step=dt/steps;
  for(let i=0;i<steps;i++){
    const previous=cube.position.clone();
    cubeVelocity.y-=2.4*step;
    cube.position.addScaledVector(cubeVelocity,step);
    portalCrossing(previous,cube.position);
    collideCube();
    cubeVelocity.multiplyScalar(Math.pow(.997,step*60));
  }
  cube.rotation.x+=cubeVelocity.z*dt;cube.rotation.z-=cubeVelocity.x*dt;
}
function renderPortals(xrCamera){
  if(!portals.blue||!portals.orange)return;
  const eye=xrCamera.isArrayCamera?xrCamera.cameras[0]:xrCamera;
  for(const [name,other] of [['blue','orange'],['orange','blue']]){
    const source=portals[name],destination=portals[other],mapping=portalMap(source,destination);
    const virtualCamera=new THREE.PerspectiveCamera();
    virtualCamera.projectionMatrix.copy(eye.projectionMatrix);
    virtualCamera.projectionMatrixInverse.copy(eye.projectionMatrixInverse);
    virtualCamera.matrixAutoUpdate=false;
    virtualCamera.matrixWorld.multiplyMatrices(mapping,eye.matrixWorld);
    virtualCamera.matrixWorldInverse.copy(virtualCamera.matrixWorld).invert();
    const sourceVisible=source.visible,destinationVisible=destination.visible;
    source.visible=false;destination.visible=false;
    renderer.setRenderTarget(source.userData.target);renderer.clear();
    renderer.render(scene,virtualCamera);
    renderer.setRenderTarget(null);
    source.visible=sourceVisible;destination.visible=destinationVisible;
  }
}
function render(_,frame){
  frameNumber++;
  if(frame&&session){
    const pose=frame.getViewerPose(referenceSpace);
    if(pose){
      const view=pose.views[0];addDepthMesh(frame,view);
      if(hitSource){
        const hits=frame.getHitTestResults(hitSource);
        if(hits.length){const hit=hits[0].getPose(referenceSpace);reticle.position.setFromMatrixPosition(new THREE.Matrix4().fromArray(hit.transform.matrix));reticle.quaternion.setFromRotationMatrix(new THREE.Matrix4().fromArray(hit.transform.matrix));reticle.visible=true}
        else reticle.visible=false;
      }
      if(frame.detectedPlanes)planeDetectionActive=frame.detectedPlanes.size>0;
    }
    if(cubeHeld&&heldInput){
      const heldPose=frame.getPose(heldInput.targetRaySpace,referenceSpace);
      if(heldPose){
        const matrix=new THREE.Matrix4().fromArray(heldPose.transform.matrix);
        const origin=new THREE.Vector3().setFromMatrixPosition(matrix);
        const direction=new THREE.Vector3(0,0,-1).transformDirection(matrix);
        if(cubeHeld==='pending'){
          // Require the controller ray to pass close to the cube; taps elsewhere do not grab it.
          const toCube=cube.position.clone().sub(origin);
          const along=toCube.dot(direction);
          const closest=origin.clone().addScaledVector(direction,Math.max(0,along));
          if(along>0&&along<2.2&&closest.distanceTo(cube.position)<.24)cubeHeld=true;
          else {cubeHeld=false;heldInput=null}
        }
        if(cubeHeld===true){cube.position.copy(origin).addScaledVector(direction,.48);heldDirection.copy(direction);cubeVelocity.set(0,0,0)}
      }
    }
  }
  const now=performance.now();
  const dt=Math.min(.05,Math.max(.001,(now-(render.lastTime||now-16.667))/1000));
  render.lastTime=now;
  if(cube&&cubeHeld!==true)updateCube(dt);
  const xrCamera=renderer.xr.getCamera(camera);
  if(portals.blue&&portals.orange)renderPortals(xrCamera);
  renderer.render(scene,camera);
}
async function enterAR(){
  if(!navigator.xr){say('WebXR is unavailable in this browser. Try a current ARCore-compatible Android browser.');return}
  try{
    if(!await navigator.xr.isSessionSupported('immersive-ar'))throw new Error('immersive-ar is not supported on this browser/device');
    const options={
      requiredFeatures:['hit-test'],
      optionalFeatures:['dom-overlay','depth-sensing','plane-detection'],
      domOverlay:{root:document.body},
      depthSensing:{usagePreference:['cpu-optimized','gpu-optimized'],dataFormatPreference:['float32','luminance-alpha']}
    };
    session=await navigator.xr.requestSession('immersive-ar',options);
    init();await renderer.xr.setSession(session);
    referenceSpace=await session.requestReferenceSpace('local');
    const viewer=await session.requestReferenceSpace('viewer');
    hitSource=await session.requestHitTestSource({space:viewer});
    session.addEventListener('selectstart',event=>{if(cube&&!cubeHeld){heldInput=event.inputSource;cubeHeld='pending'}});
    session.addEventListener('selectend',event=>{if((cubeHeld===true||cubeHeld==='pending')&&heldInput===event.inputSource){if(cubeHeld===true)cubeVelocity.copy(heldDirection).multiplyScalar(2.6);cubeHeld=false;heldInput=null}});
    session.addEventListener('end',()=>{session=null;hitSource=null;heldInput=null;cubeHeld=false;reticle.visible=false;ui.message.style.display='block';ui.viewport.classList.remove('preview');status('STANDBY')});
    ui.message.style.display='none';ui.viewport.classList.remove('preview');status('AR SESSION ACTIVE',true);
    say('Move slowly to build the room mesh. Place blue and orange portals on detected surfaces.');
  }catch(error){console.error(error);session=null;status('AR UNAVAILABLE');say('Could not start AR: '+error.message)}
}
function preview(){
  init();previewMode=true;ui.viewport.classList.add('preview');ui.message.style.display='none';status('DESKTOP PREVIEW',true);
  camera.position.set(0,1.55,4);camera.lookAt(0,1,0);
  const floor=new THREE.Mesh(new THREE.PlaneGeometry(7,7),new THREE.MeshStandardMaterial({color:0x263a48,side:THREE.DoubleSide,roughness:1}));floor.rotation.x=-Math.PI/2;floor.position.y=0;scene.add(floor);
  const grid=new THREE.GridHelper(7,28,0x4b839b,0x294556);grid.position.y=.006;scene.add(grid);
  const back=new THREE.Mesh(new THREE.PlaneGeometry(6,3),new THREE.MeshStandardMaterial({color:0x344b5b,side:THREE.DoubleSide}));back.position.set(0,1.5,-2);scene.add(back);
  const left=new THREE.Mesh(new THREE.PlaneGeometry(4,3),new THREE.MeshStandardMaterial({color:0x293e4d,side:THREE.DoubleSide}));left.rotation.y=Math.PI/2;left.position.set(-2,1.5,0);scene.add(left);
  say('Preview: tap Shoot to place portals on the center reticle. This mode is a UI/physics test, not room AR.');
  renderer.domElement.addEventListener('pointerdown',previewPointer);
}
function previewPointer(event){
  if(!previewMode)return;
  const rect=renderer.domElement.getBoundingClientRect();
  const mouse=new THREE.Vector2((event.clientX-rect.left)/rect.width*2-1,-(event.clientY-rect.top)/rect.height*2+1);
  const ray=new THREE.Raycaster();ray.setFromCamera(mouse,camera);
  const candidates=scene.children.filter(o=>o.isMesh&&o!==cube&&!Object.values(portals).includes(o));
  const hits=ray.intersectObjects(candidates,false);
  if(hits.length){reticle.position.copy(hits[0].point);reticle.quaternion.setFromUnitVectors(new THREE.Vector3(0,0,1),hits[0].face.normal.clone().transformDirection(hits[0].object.matrixWorld));reticle.visible=true;shoot()}
}
function clearAll(){
  clearScan();
  for(const key of ['blue','orange'])if(portals[key]){scene.remove(portals[key]);portals[key].userData.target.dispose();portals[key]=null}
}
$('enter').addEventListener('click',enterAR);
$('preview').addEventListener('click',preview);
$('select-blue').addEventListener('click',()=>{selectedPortal='blue';$('select-blue').classList.add('selected');$('select-orange').classList.remove('selected');say('Blue portal selected.')});
$('select-orange').addEventListener('click',()=>{selectedPortal='orange';$('select-orange').classList.add('selected');$('select-blue').classList.remove('selected');say('Orange portal selected.')});
$('shoot').addEventListener('click',shoot);
$('spawn').addEventListener('click',spawnCube);
$('scan').addEventListener('click',()=>{scanEnabled=!scanEnabled;$('scan').textContent='▦ SCAN: '+(scanEnabled?'ON':'OFF');say(scanEnabled?'Room mapping enabled.':'Room mapping paused.')});
$('clear').addEventListener('click',clearAll);
$('exit').addEventListener('click',()=>{if(session)session.end();else{ui.message.style.display='block';ui.viewport.classList.remove('preview');status('STANDBY')}});
if(navigator.xr)navigator.xr.isSessionSupported('immersive-ar').then(ok=>$('compat').textContent=ok?'AR supported. Depth mapping depends on device/browser support.':'WebXR AR not detected; desktop preview is available.').catch(()=>$('compat').textContent='Could not check WebXR support.');
else $('compat').textContent='WebXR unavailable here. Use desktop preview or a supported AR browser.';
