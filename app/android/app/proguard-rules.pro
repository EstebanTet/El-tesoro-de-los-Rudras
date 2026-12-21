# The native achievements module (cpp/achievements/ra_jni.cpp) finds these by name through JNI
# (FindClass / GetStaticMethodID), so no Kotlin code references them and R8 would strip them from
# the release APK. The class is kept too: its name is part of the JNI lookup and of the
# Java_com_sebappz_dsnes_RaNative_* symbols.
-keep class com.sebappz.dsnes.RaNative {
    public static *** httpRequest(...);
    public static *** onLoginResult(...);
    public static *** onEvent(...);
}
