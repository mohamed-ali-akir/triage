import org.jetbrains.kotlin.gradle.dsl.JvmTarget

// No Kotlin Android plugin: AGP 9 compiles the Kotlin code itself.
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

// Address of the REST API, with a trailing slash. Override it without touching the code:
//   ./gradlew :app:installDebug -Ptriage.apiBaseUrl=http://192.168.1.20:8000/api/v1/
// The default, 10.0.2.2, is how the Android emulator reaches the computer it runs on.
val apiBaseUrl: String = providers.gradleProperty("triage.apiBaseUrl").getOrElse("http://10.0.2.2:8000/api/v1/")

// Certificate pinning: fingerprints of the server certificate, comma separated.
// Optional in debug, required in release (see checkReleaseConfiguration below).
//   ./gradlew :app:assembleRelease -Ptriage.certificatePins=sha256/AAAA...=,sha256/BBBB...=
val certificatePins: List<String> = providers.gradleProperty("triage.certificatePins").getOrElse("")
    .split(',')
    .map { it.trim() }
    .filter { it.isNotEmpty() }

android {
    namespace = "fr.triage.mobile"
    // Compose 1.13 compiles against Android 37.1, a minor API level. The target stays at 35:
    // raising it changes how Android treats the application, which is a separate change.
    compileSdk {
        version = release(37) {
            minorApiLevel = 1
        }
    }

    defaultConfig {
        applicationId = "fr.triage.mobile"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        buildConfigField("String", "API_BASE_URL", "\"$apiBaseUrl\"")
        buildConfigField("String", "CERTIFICATE_PINS", "\"${certificatePins.joinToString(",")}\"")
    }

    buildTypes {
        // Plain HTTP is accepted in debug only, to talk to "php artisan serve": see
        // src/debug/res/xml/network_security_config.xml, which replaces the release one.
        release {
            // R8 removes the unused code and renames the rest. The libraries bring their own
            // rules; proguard-rules.pro keeps what Retrofit and kotlinx.serialization read by reflection.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    testOptions {
        // The ViewModel tests run on the JVM: an Android method they reach by accident
        // returns a default value instead of failing with "Method ... not mocked".
        unitTests.isReturnDefaultValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
    }
}

dependencies {
    implementation(project(":core"))

    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.navigation.compose)
    implementation(libs.kotlinx.coroutines.android)

    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    debugImplementation(libs.androidx.compose.ui.tooling)

    // Tests of the ViewModels, on the JVM: no emulator needed.
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp)

    // Tests that drive the real application on an emulator or a phone.
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.androidx.test.runner)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}

// A release build is meant for real phones: it must reach the server over HTTPS and only accept
// the certificate of that server. The check runs before any release compilation (assembleRelease,
// bundleRelease...), not when Gradle reads this file, so the debug build keeps its HTTP default.
val checkReleaseConfiguration = tasks.register("checkReleaseConfiguration") {
    group = "verification"
    description = "Refuses a release build without an HTTPS API address and certificate pins."

    val url = apiBaseUrl
    val pins = certificatePins

    doLast {
        val pinFormat = Regex("^sha256/[A-Za-z0-9+/]{43}=$")
        val problems = buildList {
            if (!url.startsWith("https://")) {
                add("La version release doit utiliser HTTPS : -Ptriage.apiBaseUrl=https://support.exemple.test/api/v1/ (reçu : \"$url\").")
            }
            // Retrofit throws at start-up when the address does not end with a slash.
            if (!url.endsWith("/")) {
                add("L'adresse de l'API doit finir par / : -Ptriage.apiBaseUrl=https://support.exemple.test/api/v1/ (reçu : \"$url\").")
            }
            if (pins.isEmpty()) {
                add("La version release doit épingler le certificat du serveur : -Ptriage.certificatePins=sha256/...=,sha256/...= (voir mobile/README.md).")
            }
            pins.filterNot { pinFormat.matches(it) }.forEach { pin ->
                add("Empreinte de certificat invalide \"$pin\" : attendu sha256/ suivi de 44 caractères base64.")
            }
        }

        if (problems.isNotEmpty()) {
            throw GradleException(problems.joinToString(separator = "\n"))
        }
    }
}

tasks.configureEach {
    if (name == "preReleaseBuild") {
        dependsOn(checkReleaseConfiguration)
    }
}
