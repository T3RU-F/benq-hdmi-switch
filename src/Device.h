#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>
#include <unistd.h>
extern CFTypeRef IOAVServiceCreateWithService(CFAllocatorRef,io_service_t);
extern int IOAVServiceWriteI2C(CFTypeRef,unsigned,unsigned,void*,unsigned);
extern int IOAVServiceReadI2C(CFTypeRef,unsigned,unsigned,void*,unsigned);
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
static NSString *failure;
static CFTypeRef connectBenQ(void){
 io_iterator_t it; io_service_t dev;
 failure=@"BenQ RL2455 が見つかりません";
 if(IOServiceGetMatchingServices(0,IOServiceMatching("IOMobileFramebufferShim"),&it)) return NULL;
 NSString *port=nil;
 while((dev=IOIteratorNext(it))){
  NSDictionary *a=CFBridgingRelease(IORegistryEntryCreateCFProperty(dev,CFSTR("DisplayAttributes"),NULL,0));
  io_string_t path;
  if([a[@"ProductAttributes"][@"ProductName"] isEqual:@"BenQ RL2455"] && !IORegistryEntryGetPath(dev,kIOServicePlane,path)){
    NSString *p=[[@(path) stringByDeletingLastPathComponent] lastPathComponent];
    port=[[p componentsSeparatedByString:@"@"] firstObject];
  }
  IOObjectRelease(dev);
 }
 IOObjectRelease(it);
 if(![port hasPrefix:@"disp"])return NULL;
 failure=@"BenQ の制御ポートが見つかりません";
 if(IOServiceGetMatchingServices(0,IOServiceMatching("DCPAVServiceProxy"),&it))return NULL;
 CFTypeRef s=NULL;
 while((dev=IOIteratorNext(it))){
  io_string_t path;
  if(!IORegistryEntryGetPath(dev,kIOServicePlane,path)&&[@(path) containsString:[NSString stringWithFormat:@"/%@:dcpav-service-epic:",port]]){
   failure=@"BenQ の制御ポートを開けません";
   s=IOAVServiceCreateWithService(NULL,dev);
   IOObjectRelease(dev);break;
  }
  IOObjectRelease(dev);
 }
 IOObjectRelease(it);return s;
}
static NSString *sendHDMI1(void){
 CFTypeRef s=connectBenQ();
 if(!s)return failure;
 unsigned char q[]={0x84,3,0x60,0,17,0x6e^0x51};
 for(int i=0;i<5;i++)q[5]^=q[i];
 usleep(60000);
 int err=IOAVServiceWriteI2C(s,0x37,0x51,q,6);
 CFRelease(s);
 return err?[NSString stringWithFormat:@"macOS の送信失敗 (%x)",err]:nil;
}
static NSString *remote(BOOL check){
 NSTask *t=[NSTask new];
 t.executableURL=[NSURL fileURLWithPath:@"/bin/sh"];
 NSString *script=[[NSBundle mainBundle] pathForResource:@"return" ofType:@"sh"];
 if(!script)return @"通信スクリプトがありません";
 t.arguments=@[script,check?@"check":@"return"];
 NSPipe *out=[NSPipe pipe];t.standardOutput=out;
 t.standardError=NSFileHandle.fileHandleWithNullDevice;
 t.standardInput=NSFileHandle.fileHandleWithNullDevice;
 if(![t launchAndReturnError:nil])return @"SSH 起動失敗";
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,16*NSEC_PER_SEC),dispatch_get_global_queue(0,0),^{if(t.running)[t terminate];});
 NSData *data=[out.fileHandleForReading readDataToEndOfFile];[t waitUntilExit];
 NSString *msg=[[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
 if(t.terminationStatus==255)return @"SSH 接続失敗 · Linux の起動と接続を確認";
 if(t.terminationStatus!=0)return msg.length?msg:@"Linux の応答なし";
 if(![msg containsString:check?@"制御ポート利用可":@"HDMI 2 送信済み"])return @"Linux の応答が不明です";
 return nil;
}
