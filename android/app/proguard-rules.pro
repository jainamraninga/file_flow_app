# Aspose ships pre-obfuscated classes. R8's optimizer rewrote constructor and
# stack-map bytecode into verifier-invalid classes on Android 17. Keep vendor classes.
-keep class com.aspose.words.** { *; }
-dontwarn sun.security.**
-dontwarn javax.naming.**
