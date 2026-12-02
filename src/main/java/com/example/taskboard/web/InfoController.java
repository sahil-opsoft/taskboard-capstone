package com.example.taskboard.web;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import java.net.InetAddress;
import java.net.UnknownHostException;
import java.util.Map;

/**
 * Reports which version of the app is answering and from which host/pod.
 * Handy for watching a rolling update or rollback happen: call it in a loop
 * and see the version and hostname change.
 */
@RestController
@RequestMapping("/api/info")
public class InfoController {

    private final String appVersion;
    private final String environment;

    public InfoController(@Value("${app.version}") String appVersion,
                          @Value("${app.environment}") String environment) {
        this.appVersion = appVersion;
        this.environment = environment;
    }

    @GetMapping
    public Map<String, String> info() {
        return Map.of(
                "app", "taskboard",
                "version", appVersion,
                "environment", environment,
                "hostname", hostname());
    }

    private static String hostname() {
        try {
            return InetAddress.getLocalHost().getHostName();
        } catch (UnknownHostException e) {
            return "unknown";
        }
    }
}
