// Makes macOS drop the MS2130 card and find it again, as a pulled cable does. It does not cut the card's power.
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/usb/IOUSBLib.h>
#include <stdio.h>
int main(void){ CFMutableDictionaryRef m=IOServiceMatching("IOUSBHostDevice"); int v=0x345f,p=0x2130;
 CFDictionarySetValue(m,CFSTR("idVendor"),CFNumberCreate(0,kCFNumberIntType,&v)); CFDictionarySetValue(m,CFSTR("idProduct"),CFNumberCreate(0,kCFNumberIntType,&p));
 io_service_t s=IOServiceGetMatchingService(kIOMainPortDefault,m); if(!s){puts("no card");return 1;}
 IOCFPlugInInterface **pl; SInt32 sc; kern_return_t k=IOCreatePlugInInterfaceForService(s,kIOUSBDeviceUserClientTypeID,kIOCFPlugInInterfaceID,&pl,&sc); printf("plugin %x\n",k); if(k)return 1;
 IOUSBDeviceInterface650 **d; (*pl)->QueryInterface(pl,CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID650),(void**)&d); (*pl)->Release(pl);
 k=(*d)->USBDeviceOpenSeize(d); printf("open %x\n",k); k=(*d)->USBDeviceReEnumerate(d,0); printf("restart %x\n",k); (*d)->USBDeviceClose(d); (*d)->Release(d); return k!=0; }
