/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1 */
#ifndef CVA5_STDIO_H
#define CVA5_STDIO_H
int  puts(const char *);
int  putstr(const char *);   /* puts without the newline */
void puthex(unsigned);       /* 0x-prefixed 32-bit hex, with the newline */
#endif /* CVA5_STDIO_H */
