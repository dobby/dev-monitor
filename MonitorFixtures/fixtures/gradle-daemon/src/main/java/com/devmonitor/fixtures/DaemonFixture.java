package com.devmonitor.fixtures;

public final class DaemonFixture {
    private DaemonFixture() {
    }

    public static void touch() {
        System.out.println("Gradle daemon fixture helper");
    }
}
