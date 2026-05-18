#ifndef PLIC_H
#define PLIC_H

#define PLIC_SOURCE_UART  10

void         plic_init(void);
unsigned int plic_claim(void);
void         plic_complete(unsigned int source);

#endif
