#include <jni.h>

// Size-comparison build only. The bridge method is intentionally unavailable.
extern "C" JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM*, void*)
{
    return JNI_VERSION_1_6;
}
