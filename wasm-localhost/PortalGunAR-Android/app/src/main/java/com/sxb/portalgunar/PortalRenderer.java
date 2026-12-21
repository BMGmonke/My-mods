package com.sxb.portalgunar;

import android.content.Context;
import android.media.Image;
import android.opengl.GLES11Ext;
import android.opengl.GLES20;
import android.opengl.GLSurfaceView;
import android.opengl.Matrix;

import com.google.ar.core.Anchor;
import com.google.ar.core.CameraIntrinsics;
import com.google.ar.core.Frame;
import com.google.ar.core.HitResult;
import com.google.ar.core.exceptions.NotYetAvailableException;
import com.google.ar.core.Plane;
import com.google.ar.core.Pose;
import com.google.ar.core.Session;
import com.google.ar.core.TrackingState;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.util.ArrayList;
import java.util.List;

import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.opengles.GL10;

/** ARCore depth scanner, persistent world point cloud, and gravity-driven portal cube. */
final class PortalRenderer implements GLSurfaceView.Renderer {
    private final Context context;
    private volatile Session session;
    private int cameraTexture=-1,cameraProgram,objectProgram;
    private int cameraPosition,cameraUv,cameraSampler,objectPosition,objectMvp,objectColor;
    private FloatBuffer quadVertices,uvBuffer,ringVertices,diskVertices,cubeVertices;
    private FloatBuffer scanBuffer;
    private final float[] projection=new float[16],view=new float[16],vp=new float[16];
    private final float[] model=new float[16],mvp=new float[16];
    private final float[] uvInput={0,1,1,1,0,0,1,0};
    private volatile float tapX,tapY;
    private volatile boolean tapPending,launchPending;
    private Anchor portalA,portalB;
    private final ArrayList<Float> scanPoints=new ArrayList<>();
    private final ArrayList<Float> scanMesh=new ArrayList<>();
    private static final int MAX_SCAN_POINTS=45000;
    private static final int MAX_MESH_FLOATS=540000;
    private long lastFrameNanos,cubeStartNanos;
    private boolean cubeActive;
    private final float[] cubePos=new float[3],cubeVel=new float[3],previousCubePos=new float[3];
    private static final float CUBE_HALF=.055f;
    private static final float GRAVITY=9.81f;

    PortalRenderer(Context c){context=c;}
    void setSession(Session s){session=s;if(cameraTexture>0&&s!=null)s.setCameraTextureName(cameraTexture);}
    void queueTap(float x,float y){tapX=x;tapY=y;tapPending=true;}
    void launchCube(){launchPending=true;}

    @Override public void onSurfaceCreated(GL10 gl,EGLConfig config){
        GLES20.glClearColor(0,0,0,1);GLES20.glEnable(GLES20.GL_DEPTH_TEST);
        cameraProgram=program(
            "#extension GL_OES_EGL_image_external : require\nattribute vec4 aPosition;attribute vec2 aUv;varying vec2 vUv;void main(){gl_Position=aPosition;vUv=aUv;}",
            "#extension GL_OES_EGL_image_external : require\nprecision mediump float;uniform samplerExternalOES uTexture;varying vec2 vUv;void main(){gl_FragColor=texture2D(uTexture,vUv);}");
        objectProgram=program(
            "attribute vec3 aPosition;uniform mat4 uMvp;uniform float uPointSize;void main(){gl_Position=uMvp*vec4(aPosition,1.0);gl_PointSize=uPointSize;}",
            "precision mediump float;uniform vec4 uColor;void main(){gl_FragColor=uColor;}");
        cameraPosition=GLES20.glGetAttribLocation(cameraProgram,"aPosition");
        cameraUv=GLES20.glGetAttribLocation(cameraProgram,"aUv");
        cameraSampler=GLES20.glGetUniformLocation(cameraProgram,"uTexture");
        objectPosition=GLES20.glGetAttribLocation(objectProgram,"aPosition");
        objectMvp=GLES20.glGetUniformLocation(objectProgram,"uMvp");
        objectColor=GLES20.glGetUniformLocation(objectProgram,"uColor");
        quadVertices=buffer(new float[]{-1,-1,1,-1,-1,1,1,1});
        uvBuffer=buffer(uvInput);ringVertices=makeRing(.24f,.205f,64);diskVertices=makeDisk(.235f,64);cubeVertices=makeCube();
        int[] ids=new int[1];GLES20.glGenTextures(1,ids,0);cameraTexture=ids[0];
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,cameraTexture);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,GLES20.GL_TEXTURE_MIN_FILTER,GLES20.GL_LINEAR);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,GLES20.GL_TEXTURE_MAG_FILTER,GLES20.GL_LINEAR);
        Session s=session;if(s!=null)s.setCameraTextureName(cameraTexture);
    }
    @Override public void onSurfaceChanged(GL10 gl,int w,int h){
        GLES20.glViewport(0,0,w,h);Session s=session;if(s!=null)s.setDisplayGeometry(android.view.Surface.ROTATION_0,w,h);
    }
    @Override public void onDrawFrame(GL10 gl){
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT|GLES20.GL_DEPTH_BUFFER_BIT);
        Session s=session;if(s==null)return;
        try{
            Frame frame=s.update();drawCamera(frame);
            if(frame.getCamera().getTrackingState()!=TrackingState.TRACKING)return;
            frame.getCamera().getProjectionMatrix(projection,0,.1f,30f);
            frame.getCamera().getViewMatrix(view,0);Matrix.multiplyMM(vp,0,projection,0,view,0);
            updateDepthScan(frame);
            if(tapPending){tapPending=false;placePortal(frame,tapX,tapY);}
            if(launchPending){launchPending=false;launchCube(frame);}
            drawScan();
            drawPortalWindow(portalA,portalB,frame.getCamera().getPose());
            drawPortalWindow(portalB,portalA,frame.getCamera().getPose());
            GLES20.glClear(GLES20.GL_DEPTH_BUFFER_BIT);
            drawPortal(portalA,new float[]{.02f,.62f,1f,1f});
            drawPortal(portalB,new float[]{1f,.34f,.035f,1f});
            if(cubeActive)stepPhysics(s,frame);
        }catch(Exception ignored){}
    }
    private void drawCamera(Frame frame){
        frame.transformDisplayUvCoords(buffer(uvInput),uvBuffer);
        GLES20.glDisable(GLES20.GL_DEPTH_TEST);GLES20.glUseProgram(cameraProgram);
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0);GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,cameraTexture);
        GLES20.glUniform1i(cameraSampler,0);quadVertices.position(0);
        GLES20.glEnableVertexAttribArray(cameraPosition);GLES20.glVertexAttribPointer(cameraPosition,2,GLES20.GL_FLOAT,false,0,quadVertices);
        uvBuffer.position(0);GLES20.glEnableVertexAttribArray(cameraUv);GLES20.glVertexAttribPointer(cameraUv,2,GLES20.GL_FLOAT,false,0,uvBuffer);
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP,0,4);
        GLES20.glDisableVertexAttribArray(cameraPosition);GLES20.glDisableVertexAttribArray(cameraUv);GLES20.glEnable(GLES20.GL_DEPTH_TEST);
    }

    /** Samples the ARCore 16-bit depth map and accumulates measured points in world space. */
    private void updateDepthScan(Frame frame){
        Image image=null;
        try{
            image=frame.acquireDepthImage16Bits();
            ByteBuffer data=image.getPlanes()[0].getBuffer();
            int rowStride=image.getPlanes()[0].getRowStride(),pixelStride=image.getPlanes()[0].getPixelStride();
            int w=image.getWidth(),h=image.getHeight();
            CameraIntrinsics intr=frame.getCamera().getImageIntrinsics();
            float[] f=intr.getFocalLength(),c=intr.getPrincipalPoint();
            Pose camera=frame.getCamera().getPose();
            final int step=8,gw=(w+step-1)/step,gh=(h+step-1)/step;
            float[][] grid=new float[gh][gw*3];
            boolean[][] valid=new boolean[gh][gw];
            for(int gy=0;gy<gh;gy++)for(int gx=0;gx<gw;gx++){
                int x=gx*step,y=gy*step,offset=y*rowStride+x*pixelStride;
                if(offset+1>=data.limit())continue;
                int mm=(data.get(offset)&255)|((data.get(offset+1)&255)<<8);
                if(mm<180||mm>6000)continue;
                float z=mm*.001f;
                float[] world=camera.transformPoint(new float[]{(x-c[0])*z/f[0],-(y-c[1])*z/f[1],-z});
                int k=gx*3;grid[gy][k]=world[0];grid[gy][k+1]=world[1];grid[gy][k+2]=world[2];valid[gy][gx]=true;
                if(scanPoints.size()/3<MAX_SCAN_POINTS){scanPoints.add(world[0]);scanPoints.add(world[1]);scanPoints.add(world[2]);}
            }
            // Join neighbouring depth samples into real world-space triangles.
            int meshStart=scanMesh.size();
            for(int gy=0;gy<gh-1;gy++)for(int gx=0;gx<gw-1;gx++){
                if(!valid[gy][gx]||!valid[gy][gx+1]||!valid[gy+1][gx]||!valid[gy+1][gx+1])continue;
                float[] a=grid[gy],b=grid[gy+1];int k=gx*3;
                float ax=a[k],ay=a[k+1],az=a[k+2],bx=a[k+3],by=a[k+4],bz=a[k+5];
                float cx=b[k],cy=b[k+1],cz=b[k+2],dx=b[k+3],dy=b[k+4],dz=b[k+5];
                if(distance(ax,ay,az,bx,by,bz)>.18f||distance(ax,ay,az,cx,cy,cz)>.18f||
                   distance(dx,dy,dz,bx,by,bz)>.18f||distance(dx,dy,dz,cx,cy,cz)>.18f)continue;
                addTriangle(ax,ay,az,bx,by,bz,cx,cy,cz);
                addTriangle(bx,by,bz,dx,dy,dz,cx,cy,cz);
            }
            if(scanMesh.size()>MAX_MESH_FLOATS){
                int remove=scanMesh.size()-MAX_MESH_FLOATS;
                remove=(remove/9)*9;
                if(remove>0)scanMesh.subList(0,remove).clear();
            }
        }catch(NotYetAvailableException ignored){}catch(Exception ignored){}
        finally{if(image!=null)image.close();}
    }
    private static float distance(float ax,float ay,float az,float bx,float by,float bz){float x=ax-bx,y=ay-by,z=az-bz;return (float)Math.sqrt(x*x+y*y+z*z);}
    private void addTriangle(float ax,float ay,float az,float bx,float by,float bz,float cx,float cy,float cz){
        scanMesh.add(ax);scanMesh.add(ay);scanMesh.add(az);scanMesh.add(bx);scanMesh.add(by);scanMesh.add(bz);scanMesh.add(cx);scanMesh.add(cy);scanMesh.add(cz);
    }
    private void drawRoomMesh(float[] color){
        int count=scanMesh.size()/3;if(count==0)return;
        float[] data=new float[scanMesh.size()];for(int i=0;i<data.length;i++)data[i]=scanMesh.get(i);
        drawRaw(buffer(data),GLES20.GL_TRIANGLES,count,vp,color,1f);
    }
    private void drawScan(){
        drawRoomMesh(new float[]{.58f,.72f,.82f,.72f});
        int count=scanPoints.size()/3;if(count==0)return;
        float[] data=new float[scanPoints.size()];for(int i=0;i<data.length;i++)data[i]=scanPoints.get(i);
        scanBuffer=buffer(data);drawPoints(scanBuffer,count,new float[]{.25f,.9f,1f,.92f});
    }
    private void drawPoints(FloatBuffer points,int count,float[] color){
        GLES20.glUseProgram(objectProgram);GLES20.glUniformMatrix4fv(objectMvp,1,false,vp,0);
        GLES20.glUniform4fv(objectColor,1,color,0);GLES20.glUniform1f(GLES20.glGetUniformLocation(objectProgram,"uPointSize"),3f);
        points.position(0);GLES20.glEnableVertexAttribArray(objectPosition);
        GLES20.glVertexAttribPointer(objectPosition,3,GLES20.GL_FLOAT,false,0,points);
        GLES20.glDrawArrays(GLES20.GL_POINTS,0,count);GLES20.glDisableVertexAttribArray(objectPosition);
    }
    private void placePortal(Frame frame,float x,float y){
        for(HitResult hit:frame.hitTest(x,y))if(hit.getTrackable() instanceof Plane){
            Plane plane=(Plane)hit.getTrackable();
            if(plane.getTrackingState()==TrackingState.TRACKING&&plane.isPoseInPolygon(hit.getHitPose())){
                Anchor a=hit.createAnchor();
                if(portalA==null||portalB!=null){if(portalA!=null)portalA.detach();if(portalB!=null)portalB.detach();portalA=a;portalB=null;}
                else portalB=a;
                cubeActive=false;break;
            }
        }
    }

    /** Draws the accumulated room scan from the paired portal's virtual camera,
     * masked to the portal aperture using the GLES stencil buffer. */
    private void drawPortalWindow(Anchor source,Anchor destination,Pose realCamera){
        if(source==null||destination==null||scanPoints.isEmpty()||
           source.getTrackingState()!=TrackingState.TRACKING||destination.getTrackingState()!=TrackingState.TRACKING)return;
        Pose halfTurn=Pose.makeRotation(new float[]{0f,1f,0f,0f});
        Pose relative=source.getPose().inverse().compose(realCamera);
        Pose virtualCamera=destination.getPose().compose(halfTurn.compose(relative));
        float[] virtualView=new float[16],virtualVp=new float[16],savedVp=vp.clone();
        virtualCamera.inverse().toMatrix(virtualView,0);
        Matrix.multiplyMM(virtualVp,0,projection,0,virtualView,0);

        GLES20.glClear(GLES20.GL_STENCIL_BUFFER_BIT);
        GLES20.glEnable(GLES20.GL_STENCIL_TEST);
        GLES20.glStencilMask(0xFF);
        GLES20.glStencilFunc(GLES20.GL_ALWAYS,1,0xFF);
        GLES20.glStencilOp(GLES20.GL_KEEP,GLES20.GL_KEEP,GLES20.GL_REPLACE);
        GLES20.glColorMask(false,false,false,false);
        GLES20.glDisable(GLES20.GL_DEPTH_TEST);
        float[] pose=new float[16];source.getPose().toMatrix(pose,0);
        drawGeometry(diskVertices,GLES20.GL_TRIANGLE_FAN,66,pose,new float[]{0,0,0,0},1f);
        GLES20.glColorMask(true,true,true,true);
        GLES20.glStencilFunc(GLES20.GL_EQUAL,1,0xFF);
        GLES20.glStencilOp(GLES20.GL_KEEP,GLES20.GL_KEEP,GLES20.GL_KEEP);
        GLES20.glEnable(GLES20.GL_DEPTH_TEST);
        GLES20.glClear(GLES20.GL_DEPTH_BUFFER_BIT);
        System.arraycopy(virtualVp,0,vp,0,16);
        float[] pts=new float[scanPoints.size()];
        for(int i=0;i<pts.length;i++)pts[i]=scanPoints.get(i);
        drawRaw(buffer(toFloatArray(scanMesh)),GLES20.GL_TRIANGLES,scanMesh.size()/3,virtualVp,new float[]{.68f,.82f,.92f,.92f},1f);
        drawPoints(buffer(pts),pts.length/3,new float[]{.35f,.95f,1f,1f});
        System.arraycopy(savedVp,0,vp,0,16);
        GLES20.glDisable(GLES20.GL_STENCIL_TEST);
    }

    private void drawPortal(Anchor anchor,float[] color){
        if(anchor==null||anchor.getTrackingState()!=TrackingState.TRACKING)return;
        anchor.getPose().toMatrix(model,0);
        float[] offset=new float[16];Matrix.setIdentityM(offset,0);Matrix.translateM(offset,0,0,.012f,0);
        float[] result=new float[16];Matrix.multiplyMM(result,0,model,0,offset,0);
        drawGeometry(ringVertices,GLES20.GL_TRIANGLE_STRIP,130,result,color,1f);
    }

    /** Launches a physical cube from the camera. Gravity is in metres/second squared. */
    private void launchCube(Frame frame){
        Pose camera=frame.getCamera().getPose();
        float[] p=camera.transformPoint(new float[]{0,0,-.55f});
        float[] v=camera.rotateVector(new float[]{0,0,-2.6f});
        System.arraycopy(p,0,cubePos,0,3);System.arraycopy(v,0,cubeVel,0,3);
        System.arraycopy(p,0,previousCubePos,0,3);lastFrameNanos=System.nanoTime();cubeStartNanos=lastFrameNanos;cubeActive=true;
    }
    private void stepPhysics(Session s,Frame frame){
        long now=System.nanoTime();float dt=lastFrameNanos==0?.016f:Math.min(.033f,(now-lastFrameNanos)*1e-9f);lastFrameNanos=now;
        System.arraycopy(cubePos,0,previousCubePos,0,3);
        cubeVel[1]-=GRAVITY*dt;
        for(int i=0;i<3;i++)cubePos[i]+=cubeVel[i]*dt;
        if(portalA!=null&&portalB!=null&&portalA.getTrackingState()==TrackingState.TRACKING&&portalB.getTrackingState()==TrackingState.TRACKING){
            if(tryTeleport(portalA,portalB)||tryTeleport(portalB,portalA)){}
        }
        // Collide against tracked ARCore planes. Plane extents are used as finite collision bounds.
        for(Plane plane:s.getAllTrackables(Plane.class)){
            if(plane.getTrackingState()!=TrackingState.TRACKING||plane.getSubsumedBy()!=null)continue;
            Pose pp=plane.getCenterPose();float[] local=pp.inverse().transformPoint(cubePos);
            if(Math.abs(local[0])>plane.getExtentX()+CUBE_HALF||Math.abs(local[2])>plane.getExtentZ()+CUBE_HALF)continue;
            float[] old=pp.inverse().transformPoint(previousCubePos);
            if(old[1]>=CUBE_HALF&&local[1]<CUBE_HALF&&cubeVel[1]<0){
                local[1]=CUBE_HALF;float[] corrected=pp.transformPoint(local);
                System.arraycopy(corrected,0,cubePos,0,3);cubeVel[1]=0;
                cubeVel[0]*=.82f;cubeVel[2]*=.82f;
            }
        }
        Matrix.setIdentityM(model,0);Matrix.translateM(model,0,cubePos[0],cubePos[1],cubePos[2]);
        Matrix.scaleM(model,0,CUBE_HALF,CUBE_HALF,CUBE_HALF);
        drawGeometry(cubeVertices,GLES20.GL_TRIANGLES,36,model,new float[]{.94f,.96f,1f,1f},1f);
        if(cubePos[1]<-8||now-cubeStartNanos>12_000_000_000L)cubeActive=false;
    }
    /** Crossing a portal plane maps position and velocity through the paired anchor transforms. */
    private boolean tryTeleport(Anchor from,Anchor to){
        Pose a=from.getPose(),b=to.getPose();
        float[] before=a.inverse().transformPoint(previousCubePos),after=a.inverse().transformPoint(cubePos);
        if(!(before[1]>0&&after[1]<=0&&Math.abs(after[0])<.20f&&Math.abs(after[2])<.30f))return false;
        after[0]=-after[0];after[2]=-after[2];after[1]=.07f;
        float[] world=b.transformPoint(after);System.arraycopy(world,0,cubePos,0,3);
        float[] localV=a.inverse().rotateVector(cubeVel);localV[0]=-localV[0];localV[2]=-localV[2];
        float[] worldV=b.rotateVector(localV);System.arraycopy(worldV,0,cubeVel,0,3);
        System.arraycopy(cubePos,0,previousCubePos,0,3);return true;
    }
    private static float[] toFloatArray(ArrayList<Float> list){float[] out=new float[list.size()];for(int i=0;i<out.length;i++)out[i]=list.get(i);return out;}
    private void drawRaw(FloatBuffer vertices,int mode,int count,float[] matrix,float[] color,float pointSize){
        if(count<=0)return;GLES20.glUseProgram(objectProgram);GLES20.glUniformMatrix4fv(objectMvp,1,false,matrix,0);GLES20.glUniform4fv(objectColor,1,color,0);GLES20.glUniform1f(GLES20.glGetUniformLocation(objectProgram,"uPointSize"),pointSize);vertices.position(0);GLES20.glEnableVertexAttribArray(objectPosition);GLES20.glVertexAttribPointer(objectPosition,3,GLES20.GL_FLOAT,false,0,vertices);GLES20.glDrawArrays(mode,0,count);GLES20.glDisableVertexAttribArray(objectPosition);
    }
    private void drawGeometry(FloatBuffer vertices,int mode,int count,float[] transform,float[] color,float pointSize){
        Matrix.multiplyMM(mvp,0,vp,0,transform,0);GLES20.glUseProgram(objectProgram);
        GLES20.glUniformMatrix4fv(objectMvp,1,false,mvp,0);GLES20.glUniform4fv(objectColor,1,color,0);
        GLES20.glUniform1f(GLES20.glGetUniformLocation(objectProgram,"uPointSize"),pointSize);
        vertices.position(0);GLES20.glEnableVertexAttribArray(objectPosition);
        GLES20.glVertexAttribPointer(objectPosition,3,GLES20.GL_FLOAT,false,0,vertices);
        GLES20.glDrawArrays(mode,0,count);GLES20.glDisableVertexAttribArray(objectPosition);
    }
    private static FloatBuffer buffer(float[] v){FloatBuffer b=ByteBuffer.allocateDirect(v.length*4).order(ByteOrder.nativeOrder()).asFloatBuffer();b.put(v).position(0);return b;}
    private static FloatBuffer makeDisk(float radius,int n){
        float[] v=new float[(n+2)*3];v[0]=0;v[1]=0;v[2]=0;
        for(int i=0;i<=n;i++){double a=2*Math.PI*i/n;int k=(i+1)*3;v[k]=(float)Math.cos(a)*radius;v[k+1]=0;v[k+2]=(float)Math.sin(a)*radius;}
        return buffer(v);
    }
    private static FloatBuffer makeRing(float outer,float inner,int n){float[] v=new float[(n+1)*6];for(int i=0;i<=n;i++){double a=2*Math.PI*i/n;float x=(float)Math.cos(a),z=(float)Math.sin(a);int k=i*6;v[k]=x*outer;v[k+1]=0;v[k+2]=z*outer;v[k+3]=x*inner;v[k+4]=0;v[k+5]=z*inner;}return buffer(v);}
    private static FloatBuffer makeCube(){return buffer(new float[]{
        -1,-1,1,1,-1,1,1,1,1,-1,-1,1,1,1,1,-1,1,1,
        1,-1,-1,-1,-1,-1,-1,1,-1,1,-1,-1,-1,1,-1,1,1,-1,
        -1,-1,-1,-1,-1,1,-1,1,1,-1,-1,-1,-1,1,1,-1,1,-1,
        1,-1,1,1,-1,-1,1,1,-1,1,-1,1,1,1,-1,1,1,1,
        -1,1,1,1,1,1,1,1,-1,-1,1,1,1,1,-1,-1,1,-1,
        -1,-1,-1,1,-1,-1,1,-1,1,-1,-1,-1,1,-1,1,-1,-1,1});}
    private static int program(String vs,String fs){int v=shader(GLES20.GL_VERTEX_SHADER,vs),f=shader(GLES20.GL_FRAGMENT_SHADER,fs),p=GLES20.glCreateProgram();GLES20.glAttachShader(p,v);GLES20.glAttachShader(p,f);GLES20.glLinkProgram(p);int[] ok={0};GLES20.glGetProgramiv(p,GLES20.GL_LINK_STATUS,ok,0);if(ok[0]==0)throw new RuntimeException(GLES20.glGetProgramInfoLog(p));return p;}
    private static int shader(int type,String src){int s=GLES20.glCreateShader(type);GLES20.glShaderSource(s,src);GLES20.glCompileShader(s);int[] ok={0};GLES20.glGetShaderiv(s,GLES20.GL_COMPILE_STATUS,ok,0);if(ok[0]==0)throw new RuntimeException(GLES20.glGetShaderInfoLog(s));return s;}
}