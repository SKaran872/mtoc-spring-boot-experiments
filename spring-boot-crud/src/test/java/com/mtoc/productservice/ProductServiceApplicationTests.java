package com.mtoc.productservice;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

@SpringBootTest
@ActiveProfiles("test")
class ProductServiceApplicationTests {

    @Test
    void contextLoads() {
        // Verifies the Spring context (and, by extension, the AOT-processed
        // bean definitions used in Tier 1-3 builds) start up cleanly.
    }
}

// MTOC-DOC: Basic integration tests verifying the application context starts up correctly
