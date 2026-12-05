plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

val backendUrl = (findProperty("siesta.backend") as String?) ?: "http://10.0.2.2:8000"
val useSdk = ((findProperty("siesta.useSensorBioSdk") as String?) ?: "true").toBoolean()

android {
    namespace = "com.siesta.app"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.siesta.app"
        minSdk = 29          // Sensor Bio SDK minimum
        targetSdk = 36
        versionCode = 1
        versionName = "0.1"
        buildConfigField("String", "BACKEND_URL", "\"$backendUrl\"")
        buildConfigField("boolean", "HAS_SENSORBIO_SDK", useSdk.toString())
    }
    buildFeatures { compose = true; buildConfig = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    // The real-SDK BandSource lives in src/sdk; a documented stub in src/nosdk keeps Replay builds working
    // if the SDK package can't be fetched (./gradlew assembleDebug -Psiesta.useSensorBioSdk=false).
    sourceSets["main"].java.srcDir(if (useSdk) "src/sdk/java" else "src/nosdk/java")
    sourceSets["main"].assets.srcDir(layout.buildDirectory.dir("generated/brandAssets"))
    packaging { resources.excludes += setOf("META-INF/{AL2.0,LGPL2.1}", "META-INF/INDEX.LIST", "META-INF/DEPENDENCIES", "META-INF/io.netty.versions.properties") }
}

kotlin { compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) } }

// Use the brand files as-is: copy the logo SVGs from ../../brand into the app's assets at build time.
val copyBrand by tasks.registering(Copy::class) {
    from(rootProject.file("../brand")) { include("siesta_wordmark_white.svg", "siesta_flame_white.svg") }
    into(layout.buildDirectory.dir("generated/brandAssets"))
}
tasks.named("preBuild") { dependsOn(copyBrand) }

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.08.00")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.2")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.2")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("com.squareup.okhttp3:okhttp:5.1.0")
    implementation("io.coil-kt.coil3:coil-compose:3.3.0")
    implementation("io.coil-kt.coil3:coil-svg:3.3.0")
    if (useSdk) implementation("com.sensorbio:sensorbio-sdk:4.3.1")
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.10.2")
}
