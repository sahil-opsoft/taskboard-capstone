package com.example.taskboard.model;

import jakarta.validation.constraints.NotNull;

public record UpdateStatusRequest(
        @NotNull(message = "status must be one of TODO, IN_PROGRESS, DONE")
        TaskStatus status) {
}
