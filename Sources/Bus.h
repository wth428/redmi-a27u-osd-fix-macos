// Only one of MacBus.c and Tests/Mock.c is linked into each executable.
#pragma once
#include <stdint.h>

typedef struct {
    uint64_t id;
    void *service;
} Bus;

int bus_open(Bus *bus);
void bus_close(Bus *bus);
int bus_current(const Bus *bus);
int bus_read(const Bus *bus, uint32_t address, uint32_t offset, uint8_t *data, uint32_t length);
int bus_send(const Bus *bus, uint8_t *packet, uint32_t length);
void bus_wait(uint32_t microseconds);
