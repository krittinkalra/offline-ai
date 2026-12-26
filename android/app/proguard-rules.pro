# Room creates databases by reflection (WorkManager's WorkDatabase_Impl,
# used by background_downloader). R8 full mode (AGP 9) strips the
# constructor otherwise and the release build crashes at startup.
-keep class * extends androidx.room.RoomDatabase { <init>(); }

# WorkManager also creates its input mergers and workers by reflection; without
# these, downloads are enqueued but never run ("Could not create Input Merger").
-keep class * extends androidx.work.InputMerger { <init>(); }
-keep class * extends androidx.work.ListenableWorker {
    <init>(android.content.Context, androidx.work.WorkerParameters);
}
