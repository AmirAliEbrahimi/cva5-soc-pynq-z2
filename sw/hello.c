/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
 *
 * Smallest useful program for this system: print a line and stop. It is also
 * the image the bitstream preloads, so a freshly programmed board prints.
 */
#include <stdio.h>

int main(void) {
    puts("Hello from CVA5");

    /* Park. Returning would land in crt0's termination loop, which is harmless
     * but makes a halted CPU look like a crashed one in a debugger. */
    for (;;);
}
