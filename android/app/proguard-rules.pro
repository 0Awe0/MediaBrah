# FFmpeg Kit registers its native methods and resolves Java callbacks by name
# when its libraries load, including methods that the app never calls directly.
-keep class com.antonkarpenko.ffmpegkit.AbiDetect {
    native <methods>;
}

-keep class com.antonkarpenko.ffmpegkit.FFmpegKitConfig {
    native <methods>;
    private static void log(long, int, byte[]);
    private static void statistics(long, int, float, float, long, double, double, double);
    private static int safOpen(int);
    private static int safClose(int);
}
