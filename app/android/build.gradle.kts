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
}
/* Flutter hands its own NDK version to every plugin, which makes Gradle fetch an NDK that the app does not use. The plugins follow the app's. */
subprojects {
    val useAppNdk = {
        val app = rootProject.findProject(":app")?.extensions?.findByName("android")
        val plugin = extensions.findByName("android")
        if (app != null && plugin != null && project.name != "app") {
            val ndk = app.withGroovyBuilder { getProperty("ndkVersion") }
            plugin.withGroovyBuilder { setProperty("ndkVersion", ndk) }
        }
    }
    if (state.executed) useAppNdk() else afterEvaluate { useAppNdk() }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
