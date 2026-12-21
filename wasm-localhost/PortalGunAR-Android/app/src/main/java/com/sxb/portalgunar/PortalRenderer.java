package com.sxb.portalgunar;

import android.content.Context;
import android.opengl.GLES11Ext;
import android.opengl.GLES20;
import android.opengl.GLSurfaceView;
import android.opengl.Matrix;

import com.google.ar.core.Anchor;
import com.google.ar.core.Frame;
import com.google.ar.core.HitResult;
import com.google.ar.core.Plane;
import com.google.ar.core.Session;
import com.google.ar.core.TrackingState;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.util.List;

import javax.microedition.khronos.egl.EGLConfig;
import javax.microedition.khronos.opengles.GL10;

final class PortalRenderer implements GLSurfaceView.Renderer {
    private final Context context;
    private Session session;
    private int cameraTexture = -1, cameraProgram, objectProgram;
    private int cameraPosition, cameraUv, cameraSampler;
    private int objectPosition, objectMvp, objectColor;
    private FloatBuffer quadVertices, quadUvs, ringVertices, cubeVertices;
    private final float[] projection = new float[16];
    private final float[] view = new float[16];
    private final float[] vp = new float[16];
    private final float[] model = new float[16];
    private final float[] mvp = new float[16];
    private final float[] uvInput = {0,1, 1,1, 0,0, 1,0};
    private final float[] uvOutput = new float[8];
    private FloatBuffer uvBuffer;
    private volatile float tapX, tapY;
    private volatile boolean tapPending, launchPending;
    private int width, height;
    private Anchor portalA, portalB;
    private long cubeStart;
    private boolean cubeFlying;

    PortalRenderer(Context context) { this.context = context; }

    void setSession(Session value) { session = value; if (cameraTexture > 0) session.setCameraTextureName(cameraTexture); }
    void queueTap(float x, float y) { tapX=x; tapY=y; tapPending=true; }
    void launchCube() { launchPending=true; }

    @Override public void onSurfaceCreated(GL10 gl, EGLConfig config) {
        GLES20.glClearColor(0,0,0,1);
        GLES20.glEnable(GLES20.GL_DEPTH_TEST);
        cameraProgram = program(
            "#extension GL_OES_EGL_image_external : require\nattribute vec4 aPosition; attribute vec2 aUv; varying vec2 vUv; void main(){gl_Position=aPosition;vUv=aUv;}",
            "#extension GL_OES_EGL_image_external : require\nprecision mediump float; uniform samplerExternalOES uTexture; varying vec2 vUv; void main(){gl_FragColor=texture2D(uTexture,vUv);}");
        objectProgram = program(
            "attribute vec3 aPosition; uniform mat4 uMvp; void main(){gl_Position=uMvp*vec4(aPosition,1.0);}",
            "precision mediump float; uniform vec4 uColor; void main(){gl_FragColor=uColor;}");
        cameraPosition=GLES20.glGetAttribLocation(cameraProgram,"aPosition");
        cameraUv=GLES20.glGetAttribLocation(cameraProgram,"aUv");
        cameraSampler=GLES20.glGetUniformLocation(cameraProgram,"uTexture");
        objectPosition=GLES20.glGetAttribLocation(objectProgram,"aPosition");
        objectMvp=GLES20.glGetUniformLocation(objectProgram,"uMvp");
        objectColor=GLES20.glGetUniformLocation(objectProgram,"uColor");
        quadVertices=buffer(new float[]{-1,-1, 1,-1, -1,1, 1,1});
        quadUvs=buffer(uvInput);
        uvBuffer=buffer(uvInput);
        ringVertices=makeRing(0.22f,0.19f,64);
        cubeVertices=makeCube();
        int[] ids=new int[1];
        GLES20.glGenTextures(1,ids,0);
        cameraTexture=ids[0];
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,cameraTexture);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,GLES20.GL_TEXTURE_MIN_FILTER,GLES20.GL_LINEAR);
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,GLES20.GL_TEXTURE_MAG_FILTER,GLES20.GL_LINEAR);
        if(session!=null) session.setCameraTextureName(cameraTexture);
    }

    @Override public void onSurfaceChanged(GL10 gl,int w,int h) {
        width=w;height=h; GLES20.glViewport(0,0,w,h);
        if(session!=null) session.setDisplayGeometry(android.view.Surface.ROTATION_0,w,h);
    }

    @Override public void onDrawFrame(GL10 gl) {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT|GLES20.GL_DEPTH_BUFFER_BIT);
        if(session==null) return;
        try {
            Frame frame=session.update();
            drawCamera(frame);
            if(frame.getCamera().getTrackingState()!=TrackingState.TRACKING) return;
            frame.getCamera().getProjectionMatrix(projection,0,0.1f,100f);
            frame.getCamera().getViewMatrix(view,0);
            Matrix.multiplyMM(vp,0,projection,0,view,0);
            if(tapPending) { tapPending=false; placePortal(frame,tapX,tapY); }
            if(launchPending) { launchPending=false; if(portalA!=null&&portalB!=null){cubeStart=System.nanoTime();cubeFlying=true;} }
            drawPortal(portalA,new float[]{0.05f,0.65f,1f,1f});
            drawPortal(portalB,new float[]{1f,0.42f,0.08f,1f});
            if(cubeFlying) drawFlyingCube();
        } catch(Exception ignored) { }
    }

    private void drawCamera(Frame frame) {
        frame.transformDisplayUvCoords(buffer(uvInput),uvBuffer);
        GLES20.glDisable(GLES20.GL_DEPTH_TEST);
        GLES20.glUseProgram(cameraProgram);
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0);
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES,cameraTexture);
        GLES20.glUniform1i(cameraSampler,0);
        quadVertices.position(0); GLES20.glEnableVertexAttribArray(cameraPosition);
        GLES20.glVertexAttribPointer(cameraPosition,2,GLES20.GL_FLOAT,false,0,quadVertices);
        uvBuffer.position(0); GLES20.glEnableVertexAttribArray(cameraUv);
        GLES20.glVertexAttribPointer(cameraUv,2,GLES20.GL_FLOAT,false,0,uvBuffer);
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP,0,4);
        GLES20.glDisableVertexAttribArray(cameraPosition); GLES20.glDisableVertexAttribArray(cameraUv);
        GLES20.glEnable(GLES20.GL_DEPTH_TEST);
    }

    private void placePortal(Frame frame,float x,float y) {
        List<HitResult> hits=frame.hitTest(x,y);
        for(HitResult hit:hits) {
            if(hit.getTrackable() instanceof Plane) {
                Plane plane=(Plane)hit.getTrackable();
                if(plane.getTrackingState()==TrackingState.TRACKING && plane.isPoseInPolygon(hit.getHitPose())) {
                    Anchor anchor=hit.createAnchor();
                    if(portalA==null || portalB!=null) { if(portalA!=null)portalA.detach(); if(portalB!=null)portalB.detach(); portalA=anchor;portalB=null; }
                    else portalB=anchor;
                    cubeFlying=false;
                    break;
                }
            }
        }
    }

    private void drawPortal(Anchor anchor,float[] color) {
        if(anchor==null || anchor.getTrackingState()!=TrackingState.TRACKING)return;
        float[] pose=new float[16];anchor.getPose().toMatrix(pose,0);
        float[] offset=new float[16];Matrix.setIdentityM(offset,0);Matrix.translateM(offset,0,0,0.012f,0);
        Matrix.multiplyMM(model,0,pose,0,offset,0);
        drawGeometry(ringVertices,GLES20.GL_TRIANGLE_STRIP,130,model,color);
    }

    private void drawFlyingCube() {
        float t=Math.min(1f,(System.nanoTime()-cubeStart)/1_100_000_000f);
        float[] a=portalA.getPose().transformPoint(new float[]{0,0.12f,0});
        float[] b=portalB.getPose().transformPoint(new float[]{0,0.12f,0});
        float smooth=t*t*(3f-2f*t);
        Matrix.setIdentityM(model,0);
        Matrix.translateM(model,0,a[0]+(b[0]-a[0])*smooth,a[1]+(b[1]-a[1])*smooth+0.08f*(float)Math.sin(t*Math.PI),a[2]+(b[2]-a[2])*smooth);
        Matrix.scaleM(model,0,0.10f,0.10f,0.10f);
        drawGeometry(cubeVertices,GLES20.GL_TRIANGLES,36,model,new float[]{0.95f,0.95f,1f,1f});
        if(t>=1f) cubeFlying=false;
    }

    private void drawGeometry(FloatBuffer vertices,int mode,int count,float[] transform,float[] color) {
        Matrix.multiplyMM(mvp,0,vp,0,transform,0);
        GLES20.glUseProgram(objectProgram);
        GLES20.glUniformMatrix4fv(objectMvp,1,false,mvp,0);
        GLES20.glUniform4fv(objectColor,1,color,0);
        vertices.position(0);GLES20.glEnableVertexAttribArray(objectPosition);
        GLES20.glVertexAttribPointer(objectPosition,3,GLES20.GL_FLOAT,false,0,vertices);
        GLES20.glDrawArrays(mode,0,count);
        GLES20.glDisableVertexAttribArray(objectPosition);
    }

    private static FloatBuffer buffer(float[] values) {
        FloatBuffer b=ByteBuffer.allocateDirect(values.length*4).order(ByteOrder.nativeOrder()).asFloatBuffer();
        b.put(values).position(0);return b;
    }
    private static FloatBuffer makeRing(float outer,float inner,int steps) {
        float[] v=new float[(steps+1)*6];
        for(int i=0;i<=steps;i++){double a=2*Math.PI*i/steps;float x=(float)Math.cos(a),z=(float)Math.sin(a);
            int k=i*6;v[k]=x*outer;v[k+1]=0;v[k+2]=z*outer;v[k+3]=x*inner;v[k+4]=0;v[k+5]=z*inner;}
        return buffer(v);
    }
    private static FloatBuffer makeCube() {
        return buffer(new float[]{
            -1,-1,1, 1,-1,1, 1,1,1, -1,-1,1, 1,1,1, -1,1,1,
            1,-1,-1, -1,-1,-1, -1,1,-1, 1,-1,-1, -1,1,-1, 1,1,-1,
            -1,-1,-1, -1,-1,1, -1,1,1, -1,-1,-1, -1,1,1, -1,1,-1,
            1,-1,1, 1,-1,-1, 1,1,-1, 1,-1,1, 1,1,-1, 1,1,1,
            -1,1,1, 1,1,1, 1,1,-1, -1,1,1, 1,1,-1, -1,1,-1,
            -1,-1,-1, 1,-1,-1, 1,-1,1, -1,-1,-1, 1,-1,1, -1,-1,1
        });
    }
    private static int program(String vertex,String fragment) {
        int vs=shader(GLES20.GL_VERTEX_SHADER,vertex),fs=shader(GLES20.GL_FRAGMENT_SHADER,fragment);
        int p=GLES20.glCreateProgram();GLES20.glAttachShader(p,vs);GLES20.glAttachShader(p,fs);GLES20.glLinkProgram(p);
        int[] ok=new int[1];GLES20.glGetProgramiv(p,GLES20.GL_LINK_STATUS,ok,0);
        if(ok[0]==0)throw new RuntimeException(GLES20.glGetProgramInfoLog(p));return p;
    }
    private static int shader(int type,String source) {
        int s=GLES20.glCreateShader(type);GLES20.glShaderSource(s,source);GLES20.glCompileShader(s);
        int[] ok=new int[1];GLES20.glGetShaderiv(s,GLES20.GL_COMPILE_STATUS,ok,0);
        if(ok[0]==0)throw new RuntimeException(GLES20.glGetShaderInfoLog(s));return s;
    }
}