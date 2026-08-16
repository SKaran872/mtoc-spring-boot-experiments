package com.mtoc.productservice.service;

import com.mtoc.productservice.dto.ProductRequest;
import com.mtoc.productservice.dto.ProductResponse;
import com.mtoc.productservice.entity.Product;
import com.mtoc.productservice.exception.ProductNotFoundException;
import com.mtoc.productservice.repository.ProductRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
public class ProductService {

    private final ProductRepository repository;

    public ProductService(ProductRepository repository) {
        this.repository = repository;
    }

    @Transactional
    public ProductResponse create(ProductRequest req) {
        Product p = new Product(req.getName(), req.getDescription(), req.getPrice(), req.getQuantity());
        return ProductResponse.from(repository.save(p));
    }

    @Transactional(readOnly = true)
    public List<ProductResponse> findAll() {
        return repository.findAll().stream().map(ProductResponse::from).toList();
    }

    @Transactional(readOnly = true)
    public ProductResponse findById(Long id) {
        return repository.findById(id)
                .map(ProductResponse::from)
                .orElseThrow(() -> new ProductNotFoundException(id));
    }

    @Transactional
    public ProductResponse update(Long id, ProductRequest req) {
        Product p = repository.findById(id).orElseThrow(() -> new ProductNotFoundException(id));
        p.setName(req.getName());
        p.setDescription(req.getDescription());
        p.setPrice(req.getPrice());
        p.setQuantity(req.getQuantity());
        return ProductResponse.from(repository.save(p));
    }

    @Transactional
    public void delete(Long id) {
        if (!repository.existsById(id)) {
            throw new ProductNotFoundException(id);
        }
        repository.deleteById(id);
    }
}

// MTOC-DOC: Service layer implementation containing core business logic for Products
