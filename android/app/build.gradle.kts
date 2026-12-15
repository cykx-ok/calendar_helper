plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.local.todobirthday"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.local.todobirthday"
        minSdk = 26
        targetSdk = 35
        versionCode = 34
        versionName = "3.4.0"
    }

    buildTypes {
        release {
            // 自用分发：沿用 debug 签名，覆盖安装不掉数据
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        buildConfig = false
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}
