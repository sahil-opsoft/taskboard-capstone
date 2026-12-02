package com.example.taskboard.service;

import com.example.taskboard.model.Task;
import com.example.taskboard.model.TaskStatus;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.MeterRegistry;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;

/**
 * In-memory task store. Data is lost on restart, which is intentional:
 * the capstone is about delivering the app, not about databases.
 */
@Service
public class TaskService {

    private final Map<Long, Task> tasks = new ConcurrentHashMap<>();
    private final AtomicLong idSequence = new AtomicLong();
    private final Counter createdCounter;

    public TaskService(MeterRegistry registry) {
        // Dotted names are the Micrometer convention; Prometheus exposes them as
        // taskboard_tasks_created_total and taskboard_tasks_open.
        this.createdCounter = Counter.builder("taskboard.tasks.created")
                .description("Total number of tasks created since the app started")
                .register(registry);

        Gauge.builder("taskboard.tasks.open", this, TaskService::countOpen)
                .description("Number of tasks that are not DONE")
                .register(registry);
    }

    public Task create(String title) {
        long id = idSequence.incrementAndGet();
        Task task = new Task(id, title.trim(), TaskStatus.TODO, Instant.now());
        tasks.put(id, task);
        createdCounter.increment();
        return task;
    }

    public List<Task> findAll() {
        return tasks.values().stream()
                .sorted(Comparator.comparingLong(Task::id))
                .toList();
    }

    public Task findById(Long id) {
        Task task = tasks.get(id);
        if (task == null) {
            throw new TaskNotFoundException(id);
        }
        return task;
    }

    public Task updateStatus(Long id, TaskStatus status) {
        Task updated = findById(id).withStatus(status);
        tasks.put(id, updated);
        return updated;
    }

    public void delete(Long id) {
        if (tasks.remove(id) == null) {
            throw new TaskNotFoundException(id);
        }
    }

    double countOpen() {
        return tasks.values().stream()
                .filter(t -> t.status() != TaskStatus.DONE)
                .count();
    }
}
