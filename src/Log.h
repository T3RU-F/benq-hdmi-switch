#import <Foundation/Foundation.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
static NSString *logFile(void){
 return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Logs/BenQSwitch/switch.log"];
}
// Only local, bounded event codes. Do not pass raw SSH data or user input.
static BOOL recordEvent(NSString *event){
 @synchronized([NSProcessInfo processInfo]){
  NSString *p=logFile();
  NSFileManager *fs=NSFileManager.defaultManager;
  if(![fs createDirectoryAtPath:p.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil])return NO;
  if([fs attributesOfItemAtPath:p error:nil].fileSize>=512*1024){
   if(rename(p.fileSystemRepresentation,[p stringByAppendingString:@".1"].fileSystemRepresentation))return NO;
  }
  int fd=open(p.fileSystemRepresentation,O_WRONLY|O_NOFOLLOW|O_CREAT|O_APPEND|O_CLOEXEC,0600);
  if(fd<0)return NO;
  NSISO8601DateFormatter *formatter=[NSISO8601DateFormatter new];
  formatter.timeZone=[NSTimeZone localTimeZone];
  NSString *line=[NSString stringWithFormat:@"%@ %@\n",[formatter stringFromDate:[NSDate date]],event];
  NSData *data=[line dataUsingEncoding:NSUTF8StringEncoding];
  BOOL ok=write(fd,data.bytes,data.length)==(ssize_t)data.length;
  close(fd);return ok;
 }
}
