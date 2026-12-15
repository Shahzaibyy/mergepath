# google_mobile_ads pulls in WorkManager, whose Room database is created by
# reflection. R8 strips the generated constructor and the release build
# crashes at launch ("Failed to create an instance of WorkDatabase").
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.** { *; }
-dontwarn androidx.work.**
