package nl.mennovanhout.nspanel_app;

import android.content.Intent;

import java.io.File;
import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/**
 * One call at start ("boot"), nothing after it. The display's timeout, brightness and sensors
 * belong to Android and NSPanel Pro Tools, so the app holds no wake lock and keeps no sensor on.
 */
public class MainActivity extends FlutterActivity {
    @Override
    public void configureFlutterEngine(FlutterEngine engine) {
        // no super call: it only looks for the generated plugin registrant, and there are no plugins
        new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "nl.mennovanhout.nspanel/boot")
                .setMethodCallHandler((call, result) -> {
                    if (!call.method.equals("boot")) {
                        result.notImplemented();
                        return;
                    }
                    File external = getExternalFilesDir(null);
                    Intent intent = getIntent();
                    Map<String, Object> boot = new HashMap<>();
                    boot.put("files", getFilesDir().getPath());
                    boot.put("external", external == null ? null : external.getPath());
                    // adb shell am start -n <this activity> --ez setup true : open the setup screen
                    boot.put("setup", intent != null && intent.getBooleanExtra("setup", false));
                    if (intent != null) intent.removeExtra("setup");
                    result.success(boot);
                });
    }
}
