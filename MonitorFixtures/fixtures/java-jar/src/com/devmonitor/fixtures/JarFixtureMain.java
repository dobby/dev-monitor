package com.devmonitor.fixtures;

import java.time.Instant;

public final class JarFixtureMain {
    private JarFixtureMain() {
    }

    public static void main(String[] args) throws Exception {
        System.out.println("Java Jar Fixture");
        System.out.println("project=dev-monitor-java-jar");
        System.out.println("started=" + Instant.now());
        while (true) {
            Thread.sleep(1000L);
        }
    }
}
