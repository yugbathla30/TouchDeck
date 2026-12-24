// The record MultitouchSupport passes to a contact-frame callback, one per finger.
//
// MultitouchSupport is private. This header only describes memory; nothing here
// links against the framework, and TouchDeckSystem finds its functions at run time.
#ifndef CMULTITOUCH_H
#define CMULTITOUCH_H

#include <stdint.h>

typedef struct {
    float x;
    float y;
} CMTPoint;

typedef struct {
    CMTPoint position;
    CMTPoint velocity;
} CMTVector;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;   // stable from touch-down to lift
    int32_t state;        // 1 start in range, 2 hover, 3 make touch, 4 touching, 5 break touch, 6 linger, 7 out of range
    int32_t fingerID;
    int32_t handID;
    CMTVector normalized; // 0 to 1, origin at the bottom left
    float total;          // total capacitance
    float pressure;
    float angle;
    float majorAxis;      // millimetres
    float minorAxis;      // millimetres
    CMTVector absolute;   // millimetres
    int32_t unknown14;
    int32_t unknown15;
    float density;
} CMTContact;

typedef void *CMTDevice;
typedef void (*CMTFrameCallback)(CMTDevice device, const CMTContact *contacts, int32_t count, double timestamp, int32_t frame);

#endif
