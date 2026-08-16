package com.mtoc.productservice.exception;

public class ProductNotFoundException extends RuntimeException {
    public ProductNotFoundException(Long id) {
        super("Product not found with id: " + id);
    }
}

// MTOC-DOC: Runtime exception thrown when a requested Product ID does not exist
