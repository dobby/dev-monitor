plugins {
    java
}

group = "com.devmonitor"
version = "0.1.0"

java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(17))
    }
}

tasks.register("daemonFixture") {
    group = "verification"
    description = "Keeps the Gradle daemon warm for process-monitoring validation."
    doLast {
        println("Gradle Daemon Fixture")
        println("project=dev-monitor-gradle-daemon")
    }
}
