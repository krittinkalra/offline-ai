# Room creates databases by reflection (WorkManager's WorkDatabase_Impl,
# used by background_downloader). R8 full mode (AGP 9) strips the
# constructor otherwise and the release build crashes at startup.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
