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
    // Build-toolchain alignment (Flutter 3.50 / AGP 9).
    //
    // Several plugins (app_settings, …) still declare their own older
    // `compileSdkVersion 33`, which AGP 9 rejects once an androidx dependency
    // requires a newer level — the build fails in CheckAarMetadata with
    // "currently compiled against android-33". Pin every library module to the
    // app's compileSdk. Registered as `afterEvaluate` so it lands AFTER the
    // plugin's own `android {}` block (which sets 33), and before the
    // `evaluationDependsOn(":app")` below forces evaluation order.
    if (name != "app") {
        afterEvaluate {
            extensions
                .findByType(com.android.build.api.dsl.LibraryExtension::class.java)
                ?.compileSdk = 36
        }
    }
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
