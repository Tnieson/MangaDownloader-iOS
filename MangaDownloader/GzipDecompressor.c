#include "GzipDecompressor.h"
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

int gzip_decompress_buffer(const uint8_t *input, size_t input_length, uint8_t **output, size_t *output_length) {
    if (!input || input_length == 0 || !output || !output_length) return Z_STREAM_ERROR;

    z_stream stream;
    memset(&stream, 0, sizeof(stream));
    stream.next_in = (Bytef *)input;
    stream.avail_in = (uInt)input_length;

    int status = inflateInit2(&stream, 15 + 32); // gzip or zlib wrapper
    if (status != Z_OK) return status;

    size_t capacity = input_length * 3;
    if (capacity < 65536) capacity = 65536;
    uint8_t *buffer = (uint8_t *)malloc(capacity);
    if (!buffer) {
        inflateEnd(&stream);
        return Z_MEM_ERROR;
    }

    do {
        if (stream.total_out >= capacity) {
            size_t next_capacity = capacity * 2;
            uint8_t *next = (uint8_t *)realloc(buffer, next_capacity);
            if (!next) {
                free(buffer);
                inflateEnd(&stream);
                return Z_MEM_ERROR;
            }
            buffer = next;
            capacity = next_capacity;
        }

        stream.next_out = buffer + stream.total_out;
        stream.avail_out = (uInt)(capacity - stream.total_out);
        status = inflate(&stream, Z_NO_FLUSH);
    } while (status == Z_OK);

    if (status != Z_STREAM_END) {
        free(buffer);
        inflateEnd(&stream);
        return status;
    }

    *output = buffer;
    *output_length = (size_t)stream.total_out;
    inflateEnd(&stream);
    return Z_OK;
}
