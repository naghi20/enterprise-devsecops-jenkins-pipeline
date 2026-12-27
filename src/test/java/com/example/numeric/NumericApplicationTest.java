package com.example.numeric;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

@SpringBootTest
@AutoConfigureMockMvc
class NumericApplicationTest {
    @Autowired
    private MockMvc mockMvc;

    @Test
    void incrementEndpointReturnsNextNumber() throws Exception {
        mockMvc.perform(get("/increment/99"))
            .andExpect(status().isOk())
            .andExpect(content().string("100"));
    }

    @Test
    void readinessEndpointIsAvailable() throws Exception {
        mockMvc.perform(get("/actuator/health/readiness"))
            .andExpect(status().isOk());
    }
}
