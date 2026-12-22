# ML Kit discovers these registrars by their manifest names and calls their
# no-argument constructors reflectively during application startup.
-keep class com.google.mlkit.common.internal.CommonComponentRegistrar { public <init>(); }
-keep class com.google.mlkit.vision.common.internal.VisionCommonRegistrar { public <init>(); }
-keep class com.google.mlkit.vision.barcode.internal.BarcodeRegistrar { public <init>(); }
