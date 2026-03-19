package com.devmonitor.fixtures;

import java.time.Instant;

public final class MainClassFixtureMain {
    private MainClassFixtureMain() {
    }

    public static void main(String[] args) throws Exception {
        System.out.println("Java Main Class Fixture");
        System.out.println("project=dev-monitor-java-main");
        System.out.println("started=" + Instant.now());
        while (true) {
            Thread.sleep(1000L);
        }
    }
}
