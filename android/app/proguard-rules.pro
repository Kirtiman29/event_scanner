# ML Kit discovers these registrars by reflection from Android manifest metadata.
# Keep their names and constructors when R8 optimizes the release APK.
-keep class com.google.mlkit.** implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
    *;
}
