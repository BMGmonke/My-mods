package com.sxb.portalgunar;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.opengl.GLSurfaceView;
import android.os.Bundle;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.TextView;

import com.google.ar.core.ArCoreApk;
import com.google.ar.core.Session;

public final class MainActivity extends Activity {
    private Session session;
    private PortalRenderer renderer;
    private GLSurfaceView surface;
    private TextView status;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().getDecorView().setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION |
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        FrameLayout root=new FrameLayout(this);
        surface=new GLSurfaceView(this);
        surface.setEGLContextClientVersion(2);
        surface.setEGLConfigChooser(8,8,8,8,16,8); // request an 8-bit stencil buffer for portal apertures
        renderer=new PortalRenderer(this);
        surface.setRenderer(renderer);
        surface.setRenderMode(GLSurfaceView.RENDERMODE_CONTINUOUSLY);
        surface.setOnTouchListener((v,event)->{
            if(event.getAction()==MotionEvent.ACTION_UP) renderer.queueTap(event.getX(),event.getY());
            return true;
        });
        root.addView(surface);
        status=new TextView(this);
        status.setText("PORTAL GUN AR  •  Move slowly to scan your room");
        status.setTextColor(Color.WHITE);status.setTextSize(14);
        status.setPadding(18,14,18,14);status.setBackgroundColor(0x9908101E);
        root.addView(status,new FrameLayout.LayoutParams(-1,-2,Gravity.TOP));
        Button throwButton=new Button(this);
        throwButton.setText("THROW CUBE");throwButton.setAllCaps(false);
        throwButton.setOnClickListener(v->{renderer.launchCube();status.setText("Cube launched · Tap surfaces to reposition portals");});
        FrameLayout.LayoutParams bp=new FrameLayout.LayoutParams(-2,-2,Gravity.BOTTOM|Gravity.CENTER_HORIZONTAL);
        bp.bottomMargin=28;root.addView(throwButton,bp);
        setContentView(root);
        checkArCore();
    }

    private void checkArCore() {
        ArCoreApk.Availability availability=ArCoreApk.getInstance().checkAvailability(this);
        if(!availability.isSupported()){status.setText("ARCore unavailable. Install/update Google Play Services for AR.");return;}
        if(checkSelfPermission(Manifest.permission.CAMERA)!=PackageManager.PERMISSION_GRANTED)
            requestPermissions(new String[]{Manifest.permission.CAMERA},7);
        else initializeSession();
    }

    private void initializeSession() {
        try {
            ArCoreApk.InstallStatus install=ArCoreApk.getInstance().requestInstall(this,true);
            if(install==ArCoreApk.InstallStatus.INSTALL_REQUESTED){status.setText("Install Google Play Services for AR, then reopen this app.");return;}
            if(session!=null)session.close();
            session=new Session(this);
            com.google.ar.core.Config config=new com.google.ar.core.Config(session);
            config.setPlaneFindingMode(com.google.ar.core.Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL);
            if(session.isDepthModeSupported(com.google.ar.core.Config.DepthMode.AUTOMATIC))
                config.setDepthMode(com.google.ar.core.Config.DepthMode.AUTOMATIC);
            session.configure(config);
            renderer.setSession(session);
            session.resume();
            status.setText("Scan the room. Tap a detected floor twice to place linked portals.");
            surface.onResume();
        } catch(Exception e){status.setText("AR startup failed: "+e.getClass().getSimpleName()+": "+e.getMessage());}
    }

    @Override public void onRequestPermissionsResult(int requestCode,String[] permissions,int[] results) {
        super.onRequestPermissionsResult(requestCode,permissions,results);
        if(requestCode==7&&results.length>0&&results[0]==PackageManager.PERMISSION_GRANTED)initializeSession();
        else if(requestCode==7)status.setText("Camera permission is required for AR.");
    }
    @Override protected void onResume(){super.onResume();if(surface!=null&&session!=null){try{session.resume();surface.onResume();}catch(Exception e){status.setText("AR resume failed: "+e.getMessage());}}}
    @Override protected void onPause(){if(session!=null)session.pause();if(surface!=null)surface.onPause();super.onPause();}
    @Override protected void onDestroy(){if(session!=null){session.close();session=null;}super.onDestroy();}
}