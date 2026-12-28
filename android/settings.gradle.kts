pluginManagement {
    val flutterSdkPath =
        run {
            val properties = java.util.Properties()
            file("local.properties").inputStream().use { properties.load(it) }
            val flutterSdkPath = properties.getProperty("flutter.sdk")
            require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
            flutterSdkPath
        }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.3.1" apply false
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")

// ~/.gradle/gradle.properties tiene prioridad sobre android/gradle.properties.
val gradleMaxMb = Runtime.getRuntime().maxMemory() / (1024 * 1024)
if (gradleMaxMb > 4096) {
    System.err.println(
        "AVISO: Gradle puede usar $gradleMaxMb MB de RAM. Quita org.gradle.jvmargs de " +
            "${gradle.gradleUserHomeDir}/gradle.properties: anula el limite de este proyecto.",
    )
}
