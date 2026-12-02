package com.example.taskboard.web;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

/**
 * Fault-injection endpoints used by the mentor during the failure drills
 * (error spikes, slow responses, pod restarts).
 *
 * Disabled unless the environment variable APP_CHAOS_ENABLED=true is set,
 * so it never exists in a normal deployment.
 */
@RestController
@RequestMapping("/chaos")
@ConditionalOnProperty(name = "app.chaos.enabled", havingValue = "true")
public class ChaosController {

    private static final long MAX_DELAY_MS = 10_000;

    @GetMapping("/error")
    @ResponseStatus(HttpStatus.INTERNAL_SERVER_ERROR)
    public Map<String, String> error() {
        return Map.of("message", "Injected failure");
    }

    @GetMapping("/slow")
    public Map<String, Long> slow(@RequestParam(defaultValue = "2000") long ms) throws InterruptedException {
        long delay = Math.min(Math.max(ms, 0), MAX_DELAY_MS);
        Thread.sleep(delay);
        return Map.of("delayedMs", delay);
    }

    @GetMapping("/crash")
    public Map<String, String> crash() {
        Thread killer = new Thread(() -> {
            try {
                Thread.sleep(500);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
            System.exit(1); // NOSONAR - deliberate, this is the chaos endpoint
        });
        killer.start();
        return Map.of("message", "Exiting in 500 ms");
    }
}
