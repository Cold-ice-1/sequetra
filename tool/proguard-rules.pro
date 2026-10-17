# Sequetra release keep rules.
#
# shared_preferences_android 2.5.x calls its Kotlin suspend APIs from
# Dart through JNI, resolving methods at runtime by their exact JVM
# signatures (e.g. SharedPreferencesApiRegistrar.getAll with a
# kotlin.coroutines.Continuation parameter). If R8 renames
# kotlin.coroutines.Continuation, the lookup fails with
# NoSuchMethodError and the app cannot start — debug builds are
# unaffected, which is why only release APKs broke (beta.3/beta.3.1).
# Keep the Kotlin runtime and the plugin's classes unobfuscated.
-keep class kotlin.** { *; }
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class io.flutter.plugins.** { *; }
