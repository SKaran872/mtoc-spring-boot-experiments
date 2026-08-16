package com.mtoc.productservice.config;

import com.mtoc.productservice.dto.ProductRequest;
import com.mtoc.productservice.dto.ProductResponse;
import com.mtoc.productservice.entity.Product;
import org.springframework.aot.hint.MemberCategory;
import org.springframework.aot.hint.RuntimeHints;
import org.springframework.aot.hint.RuntimeHintsRegistrar;
import org.springframework.context.annotation.ImportRuntimeHints;

/**
 * Spring Boot 3's AOT engine auto-detects reflection needs for most
 * @RestController / @Entity types. This registrar is an explicit safety
 * net for Tier 2 (Static Native) and Tier 3 (PGO Native) GraalVM builds,
 * where Jackson (de)serialization and Hibernate proxying occasionally
 * need reflection hints the auto-detection misses.
 *
 * Attach with @ImportRuntimeHints(NativeRuntimeHints.class) on the main
 * application class if you see MissingReflectionRegistrationError at
 * runtime in the Tier 2/3 container logs.
 */
public class NativeRuntimeHints implements RuntimeHintsRegistrar {

    @Override
    public void registerHints(RuntimeHints hints, ClassLoader classLoader) {
        hints.reflection()
                .registerType(Product.class, MemberCategory.values())
                .registerType(ProductRequest.class, MemberCategory.values())
                .registerType(ProductResponse.class, MemberCategory.values());
    }
}

// MTOC-DOC: AOT and reflection configuration hints registrar
