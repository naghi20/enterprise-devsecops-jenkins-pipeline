package com.example.numeric;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class NumericController {
    @GetMapping("/increment/{value}")
    public int increment(@PathVariable int value) {
        return value + 1;
    }
}
