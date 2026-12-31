#pragma once
#include <stddef.h>
void* malloc(size_t); void* calloc(size_t, size_t); void free(void*); void* realloc(void*, size_t);
int abs(int); void abort(void); int atexit(void (*)(void)); char* getenv(const char*);
void qsort(void*, size_t, size_t, int (*)(const void*, const void*));
void* bsearch(const void*, const void*, size_t, size_t, int (*)(const void*, const void*));
