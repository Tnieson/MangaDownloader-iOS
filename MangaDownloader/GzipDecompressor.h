#ifndef GZIP_DECOMPRESSOR_H
#define GZIP_DECOMPRESSOR_H

#include <stddef.h>
#include <stdint.h>

/// Decompresses gzip or zlib data. The caller owns *output and must free it.
int gzip_decompress_buffer(const uint8_t *input, size_t input_length, uint8_t **output, size_t *output_length);

#endif
