package com.devmonitor.fixtures;

import java.time.Instant;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;

@SpringBootApplication
public class Application {
    public static void main(String[] args) {
        SpringApplication.run(Application.class, args);
    }

    @Bean
    CommandLineRunner runner() {
        return args -> {
            Thread worker = new Thread(() -> {
                System.out.println("Spring Boot Fixture");
                System.out.println("project=dev-monitor-spring-boot");
                System.out.println("started=" + Instant.now());
                while (true) {
                    try {
                        Thread.sleep(1000L);
                    } catch (InterruptedException ignored) {
                        Thread.currentThread().interrupt();
                        return;
                    }
                }
            }, "spring-boot-fixture-worker");
            worker.setDaemon(false);
            worker.start();
        };
    }
}
