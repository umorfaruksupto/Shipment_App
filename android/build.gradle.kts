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
    // Use an absolute path under the root project build dir to avoid
    // cross-drive relative-path failures on Windows (D: project vs C: pub cache).
    val subBuildDir = File(newBuildDir.asFile.absolutePath, project.name)
    project.layout.buildDirectory.set(subBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
