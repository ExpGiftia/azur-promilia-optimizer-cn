// Only the private test client participates in this cache fixture.
#include "optimizer.h"
extern BOOL fixture_busy(void);
#define game_busy fixture_busy
#include "../native/cache.c"
