package com.example.taskboard.web;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Covers the chaos endpoints that are safe to call in a test.
 * /chaos/crash is deliberately not called here because it terminates the JVM.
 */
@SpringBootTest(properties = "app.chaos.enabled=true")
@AutoConfigureMockMvc
class ChaosControllerTest {

    @Autowired
    private MockMvc mvc;

    @Test
    void errorEndpointReturns500() throws Exception {
        mvc.perform(get("/chaos/error"))
                .andExpect(status().isInternalServerError());
    }

    @Test
    void slowEndpointDelaysAndCapsTheValue() throws Exception {
        mvc.perform(get("/chaos/slow").param("ms", "50"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.delayedMs").value(50));
    }

    @Test
    void slowEndpointTreatsNegativeAsZero() throws Exception {
        mvc.perform(get("/chaos/slow").param("ms", "-5"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.delayedMs").value(0));
    }
}
