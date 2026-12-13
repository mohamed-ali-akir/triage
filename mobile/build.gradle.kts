// Plugins are declared once here and applied in each module.
// AGP 9 compiles Kotlin itself; the Kotlin plugin declared here sets the version it uses.
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.jvm) apply false
    alias(libs.plugins.kotlin.compose) apply false
    alias(libs.plugins.kotlin.serialization) apply false
}
