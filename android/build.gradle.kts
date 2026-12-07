allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)

    // Force all plugin modules to use compileSdk 36
    // Fix for flutter_internet_speed_test_pro (hardcoded sdk 33) and others.
    // Skip :app — compileSdk đã set trực tiếp trong app/build.gradle.kts.
    if (project.name != "app") {
        afterEvaluate {
            val androidExt = project.extensions.findByName("android")
            when (androidExt) {
                is com.android.build.gradle.LibraryExtension -> {
                    androidExt.compileSdk = 36
                    androidExt.lint.checkReleaseBuilds = false
                    androidExt.lint.abortOnError = false
                }
                is com.android.build.gradle.AppExtension -> {
                    androidExt.compileSdkVersion(36)
                    androidExt.lintOptions.isCheckReleaseBuilds = false
                    androidExt.lintOptions.isAbortOnError = false
                }
            }
        }
    }

    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}