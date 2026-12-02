package com.example.taskboard.web;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest(properties = {"app.version=9.9.9", "app.environment=test"})
@AutoConfigureMockMvc
class InfoAndActuatorTest {

    @Autowired
    private MockMvc mvc;

    @Test
    void infoReportsConfiguredVersionAndEnvironment() throws Exception {
        mvc.perform(get("/api/info"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.app").value("taskboard"))
                .andExpect(jsonPath("$.version").value("9.9.9"))
                .andExpect(jsonPath("$.environment").value("test"))
                .andExpect(jsonPath("$.hostname").isNotEmpty());
    }

    @Test
    void livenessAndReadinessProbesAreUp() throws Exception {
        // Kubernetes probes in the capstone point at these two endpoints
        mvc.perform(get("/actuator/health/liveness"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
        mvc.perform(get("/actuator/health/readiness"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
    }

    @Test
    void chaosEndpointsDoNotExistByDefault() throws Exception {
        mvc.perform(get("/chaos/error"))
                .andExpect(status().isNotFound());
    }
}
