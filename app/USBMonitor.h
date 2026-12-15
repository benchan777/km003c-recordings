#import <IOKit/IOKitLib.h>
#import <IOKit/IOKitKeys.h>

// Listen only for the KM003C. IOKit delivers on the same queue as AppKit.
// Drain *both* initial iterators and every notification to rearm delivery.
@interface KMUSBMonitor : NSObject {
    IONotificationPortRef _port;
    io_iterator_t _attached, _removed;
}
@property(nonatomic,copy) dispatch_block_t changed;
- (BOOL)start;
@end

static void KMDrainUSB(io_iterator_t iterator) {
    io_object_t entry;
    while ((entry=IOIteratorNext(iterator))) IOObjectRelease(entry);
}
static void KMUSBEvent(void *context,io_iterator_t iterator) {
    KMDrainUSB(iterator);
    KMUSBMonitor *monitor=(__bridge KMUSBMonitor *)context;
    if(monitor.changed) monitor.changed();
}
@implementation KMUSBMonitor
- (BOOL)watch:(const char *)event iterator:(io_iterator_t *)iterator {
    NSMutableDictionary *match=CFBridgingRelease(IOServiceMatching("IOUSBHostDevice"));
    if(!match)return NO;
    match[@"idVendor"]=@0x5fc9;
    match[@"idProduct"]=@0x0063;
    // The matching call consumes its dictionary, including on failure.
    kern_return_t result=IOServiceAddMatchingNotification(_port,event,
        (__bridge_retained CFDictionaryRef)match,KMUSBEvent,(__bridge void *)self,iterator);
    if(result!=KERN_SUCCESS)return NO;
    KMDrainUSB(*iterator);
    return YES;
}
- (BOOL)start {
    _port=IONotificationPortCreate(kIOMainPortDefault);
    if(!_port)return NO;
    IONotificationPortSetDispatchQueue(_port,dispatch_get_main_queue());
    return [self watch:kIOTerminatedNotification iterator:&_removed] &&
        [self watch:kIOFirstMatchNotification iterator:&_attached];
}
- (void)dealloc {
    if(_attached)IOObjectRelease(_attached);
    if(_removed)IOObjectRelease(_removed);
    if(_port)IONotificationPortDestroy(_port);
}
@end
