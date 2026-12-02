package com.example.taskboard.model;

import java.time.Instant;

public record Task(Long id, String title, TaskStatus status, Instant createdAt) {

    public Task withStatus(TaskStatus newStatus) {
        return new Task(id, title, newStatus, createdAt);
    }
}
