package com.mtoc.productservice.repository;

import com.mtoc.productservice.entity.Product;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

@Repository
public interface ProductRepository extends JpaRepository<Product, Long> {
}

// MTOC-DOC: Spring Data JPA Repository for executing Database queries on Product entity
