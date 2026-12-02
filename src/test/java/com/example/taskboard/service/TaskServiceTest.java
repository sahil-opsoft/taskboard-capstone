package com.example.taskboard.service;

import com.example.taskboard.model.Task;
import com.example.taskboard.model.TaskStatus;
import io.micrometer.core.instrument.simple.SimpleMeterRegistry;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

class TaskServiceTest {

    private TaskService service;
    private SimpleMeterRegistry registry;

    @BeforeEach
    void setUp() {
        registry = new SimpleMeterRegistry();
        service = new TaskService(registry);
    }

    @Test
    void createAssignsIdTrimsTitleAndStartsAsTodo() {
        Task task = service.create("  Write Jenkinsfile  ");

        assertEquals(1L, task.id());
        assertEquals("Write Jenkinsfile", task.title());
        assertEquals(TaskStatus.TODO, task.status());
    }

    @Test
    void findAllReturnsTasksInCreationOrder() {
        service.create("first");
        service.create("second");

        var tasks = service.findAll();

        assertEquals(2, tasks.size());
        assertEquals("first", tasks.get(0).title());
        assertEquals("second", tasks.get(1).title());
    }

    @Test
    void findByIdThrowsWhenMissing() {
        assertThrows(TaskNotFoundException.class, () -> service.findById(99L));
    }

    @Test
    void updateStatusChangesOnlyTheStatus() {
        Task created = service.create("deploy to cluster");

        Task updated = service.updateStatus(created.id(), TaskStatus.DONE);

        assertEquals(TaskStatus.DONE, updated.status());
        assertEquals(created.title(), updated.title());
        assertEquals(TaskStatus.DONE, service.findById(created.id()).status());
    }

    @Test
    void updateStatusThrowsWhenMissing() {
        assertThrows(TaskNotFoundException.class, () -> service.updateStatus(5L, TaskStatus.DONE));
    }

    @Test
    void deleteRemovesTaskAndThrowsWhenMissing() {
        Task created = service.create("temporary");

        service.delete(created.id());

        assertTrue(service.findAll().isEmpty());
        assertThrows(TaskNotFoundException.class, () -> service.delete(created.id()));
    }

    @Test
    void metricsTrackCreatedAndOpenTasks() {
        Task a = service.create("a");
        service.create("b");
        service.updateStatus(a.id(), TaskStatus.DONE);

        assertEquals(2.0, registry.get("taskboard.tasks.created").counter().count());
        assertEquals(1.0, registry.get("taskboard.tasks.open").gauge().value());
    }
}
