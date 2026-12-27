package com.example.numeric;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;

class NumericControllerTest {
    private final NumericController controller = new NumericController();

    @Test
    void incrementsNinetyNineToOneHundred() {
        assertEquals(100, controller.increment(99));
    }

    @Test
    void incrementsNegativeValue() {
        assertEquals(0, controller.increment(-1));
    }
}
