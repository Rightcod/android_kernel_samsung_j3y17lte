#ifndef _LINUX_BITS_H
#define _LINUX_BITS_H

#include <linux/bitops.h>

#ifndef BITS_PER_TYPE
#define BITS_PER_TYPE(type) (sizeof(type) * BITS_PER_BYTE)
#endif

#endif /* _LINUX_BITS_H */
