package com.mtoc.productservice;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * Entry point for the MTOC benchmark target application.
 *
 * This service is intentionally simple (single CRUD entity) so that
 * measured differences in TTFR / RSS / throughput across Tiers 0-3
 * are attributable to the runtime/compilation strategy, not to
 * application complexity.
 */
@SpringBootApplication
public class ProductServiceApplication {

    public static void main(String[] args) {
        long start = System.currentTimeMillis();
        SpringApplication.run(ProductServiceApplication.class, args);
        long elapsed = System.currentTimeMillis() - start;
        // Emitted so benchmark harnesses can grep container logs for a
        // JVM-side startup measurement to sanity-check TTFR from outside.
        System.out.println("MTOC_STARTUP_MS=" + elapsed);
    }
}

// MTOC-DOC: MTOC benchmark entry point application starter class
