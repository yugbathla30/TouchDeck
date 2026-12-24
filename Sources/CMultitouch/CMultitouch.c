#include "CMultitouch.h"

// A different size means Apple changed the record and every field below is suspect.
_Static_assert(sizeof(CMTContact) == 96, "MultitouchSupport contact record changed size");
