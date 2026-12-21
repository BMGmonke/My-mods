package com.sxb.portalgunar;

import android.Manifest;
import android.app.Activity;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.google.ar.core.ArCoreApk;
import com.google.ar.core.Config;
import com.google.ar.core.Session;

public final class MainActivity extends Activity {
    private Session session;
    private TextView status;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().getDecorView().setSystemUiVisibility(
             View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        );

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setGravity(Gravity.CENTER);
        root.setPadding(32, 32, 32, 32);
        root.setBackgroundColor(Color.rgb(8, 12, 22));

        TextView title = new TextView(this);
        title.setText("PORTAL GUN AR");
        title.setTextColor(Color.WHITE);
        title.setTextSize(28);
        title.setGravity(Gravity.CENTER);

        status = new TextView(this);
        status.setText("Checking ARCore support…");
        status.setTextColor(Color.rgb(120, 210, 255));
        status.setTextSize(16);
        status.setGravity(Gravity.CENTER);
        status.setPadding(0, 28, 0, 0);

        TextView note = new TextView(this);
        note.setText("NATIVE ANDROID BUILD · EXPERIMENT 001\nARCore runtime foundation");
        note.setTextColor(Color.LTGRAY);
        note.setTextSize(12);
        note.setGravity(Gravity.CENTER);
        note.setPadding(0, 24, 0, 0);

        root.addView(title);
        root.addView(status);
        root.addView(note);
        setContentView(root);
        checkArCore();
    }

    private void checkArCore() {
        ArCoreApk.Availability availability = ArCoreApk.getInstance().checkAvailability(this);
        if (!availability.isSupported()) {
            status.setText("ARCore is not supported on this device or Google Play Services for AR is unavailable.");
            return;
        }
        status.setText("ARCore supported. Camera permission is required to initialize the room-scanning runtime.");
        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.CAMERA}, 7);
        } else {
            initializeSession();
        }
    }

    private void initializeSession() {
        try {
            ArCoreApk.InstallStatus install = ArCoreApk.getInstance().requestInstall(this, true);
            if (install == ArCoreApk.InstallStatus.INSTALL_REQUESTED) {
                status.setText("Install or update Google Play Services for AR, then reopen Portal Gun AR.");
                return;
            }
            if (session != null) session.close();
            session = new Session(this);
            Config config = new Config(session);
            config.setPlaneFindingMode(Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL);
            if (session.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                config.setDepthMode(Config.DepthMode.AUTOMATIC);
                status.setText("ARCore ready · plane detection + depth mode available. Rendering and portal interaction are the next implementation stage.");
            } else {
                config.setDepthMode(Config.DepthMode.DISABLED);
                status.setText("ARCore ready · plane detection available, depth mode unsupported on this device.");
            }
            session.configure(config);
        } catch (Exception error) {
            status.setText("ARCore initialization failed: " + error.getClass().getSimpleName() + " — " + error.getMessage());
        }
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(requestCode, permissions, results);
        if (requestCode == 7 && results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
            initializeSession();
        } else if (requestCode == 7) {
            status.setText("Camera permission denied. ARCore cannot start.");
        }
    }

    @Override
    protected void onDestroy() {
        if (session != null) {
            session.close();
            session = null;
        }
        super.onDestroy();
    }
}
