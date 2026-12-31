#pragma once
#include <stddef.h>
typedef struct FILE FILE; extern FILE* stderr; int printf(const char*, ...); int snprintf(char*, unsigned long, const char*, ...); int fprintf(FILE*, const char*, ...);
