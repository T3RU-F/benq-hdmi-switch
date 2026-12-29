#import <Cocoa/Cocoa.h>
static NSString *app,*agent,*res;
static NSFileManager *fm;
static NSString *path(NSString *file){return [res stringByAppendingPathComponent:file];}
static BOOL exists(NSString *p){return [fm fileExistsAtPath:p];}
static NSDictionary *loginInfo(NSString *file){
 return @{@"Label":NSBundle.mainBundle.bundleIdentifier,@"ProgramArguments":@[@"/usr/bin/open",@"-g",file],@"RunAtLoad":@YES,@"LimitLoadToSessionType":@"Aqua"};
}
static BOOL matches(void){
 return [[NSDictionary dictionaryWithContentsOfFile:agent] isEqual:loginInfo(app)];
}
static BOOL installed(void){
 return [@[@"/Applications",[NSHomeDirectory() stringByAppendingPathComponent:@"Applications"]] containsObject:app.stringByDeletingLastPathComponent];
}
static void migrate(void){
 fm=NSFileManager.defaultManager;res=NSBundle.mainBundle.resourcePath;app=NSBundle.mainBundle.bundlePath;
 agent=[NSHomeDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"Library/LaunchAgents/%@.plist",NSBundle.mainBundle.bundleIdentifier]];
 NSString *old=[NSHomeDirectory() stringByAppendingPathComponent:@"Applications/BenQSwitch.app"];
 if(installed() && !matches() && [[NSDictionary dictionaryWithContentsOfFile:agent] isEqual:loginInfo(old)]){
   [loginInfo(app) writeToFile:agent atomically:YES];
 }
}
static int executeTask(NSString *exe,NSArray *args,NSData *input,NSString **output){
 NSTask *t=[NSTask new];t.executableURL=[NSURL fileURLWithPath:exe];t.arguments=args;
 NSPipe *in=[NSPipe pipe],*out=[NSPipe pipe];
 t.standardInput=in;t.standardOutput=out;t.standardError=NSFileHandle.fileHandleWithNullDevice;
 if(![t launchAndReturnError:nil])return -1;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,65*NSEC_PER_SEC),dispatch_get_global_queue(0,0),^{if(t.running)[t terminate];});
 if(input)[in.fileHandleForWriting writeData:input error:nil];
 [in.fileHandleForWriting closeFile];
 NSData *data=[out.fileHandleForReading readDataToEndOfFile];[t waitUntilExit];
 if(output)*output=[[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
 return t.terminationStatus;
}
static int ssh(NSString *name,NSData *pw,NSString **out){
 NSString *cmd=[NSString stringWithContentsOfFile:path([name stringByAppendingString:@".txt"]) encoding:NSUTF8StringEncoding error:nil];
 if(!cmd.length||executeTask(@"/usr/bin/codesign",@[@"--verify",NSBundle.mainBundle.bundlePath],nil,NULL))return -1;
 return executeTask(@"/usr/bin/ssh",@[@"-T",@"-oBatchMode=yes",@"-oStrictHostKeyChecking=yes",@"-oConnectTimeout=6",@"-oServerAliveInterval=5",@"-oServerAliveCountMax=2",@"-oForwardAgent=no",@"-oClearAllForwardings=yes",@"display-host",cmd],pw,out);
}
static NSString *linuxStatus(void){
 NSString *s=nil;if(ssh(@"status",nil,&s))return @"確認できません";
 return @{@"ENABLED":@"有効",@"DISABLED":@"無効",@"ABSENT":@"未設定",@"PARTIAL":@"一部のみ有効"}[s]?:@"状態不明";
}
static NSString *localStatus(void){
 if(!installed())return @"アプリケーションに移動";
 if(exists(agent)&&!matches())return @"起動先を確認してください";
 return matches()?@"有効":@"無効";
}
static NSString *preflight(void){
 if(!installed())return @"Applications にコピーしてから開いてください。";
 if(exists(agent)&&!matches())return @"別のログイン設定があるため変更しませんでした。";
 return nil;
}
static NSString *local(BOOL on){
 NSString *err=preflight();if(err)return err;
 if(on){
  if(![fm createDirectoryAtPath:agent.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil]||
    ![loginInfo(app) writeToFile:agent atomically:YES]||!matches())return @"自動起動を設定できません。";
 }else if(matches()&&![fm removeItemAtPath:agent error:nil])return @"自動起動を解除できません。";
 return nil;
}
@interface Manager:NSObject<NSWindowDelegate>
-(void)present;
@end
static NSWindow *w;
static NSTextField *hostLabel,*remoteLabel,*note;
static NSButton *enable,*disable,*refresh;
static BOOL settingsBusy;
static NSTextField *text(NSString *s,int x,int y,int width,int h,int size,BOOL bold){
 NSTextField *v=[NSTextField wrappingLabelWithString:s];v.frame=NSMakeRect(x,y,width,h);
 v.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];[w.contentView addSubview:v];return v;
}
@implementation Manager
-(BOOL)windowShouldClose:(NSWindow*)win{return !settingsBusy;}
-(NSButton*)button:(NSString*)title x:(int)x width:(int)width tag:(int)tag{
 NSButton *b=[NSButton buttonWithTitle:title target:self action:@selector(tap:)];b.tag=tag;b.frame=NSMakeRect(x,20,width,40);[w.contentView addSubview:b];return b;
}
-(void)tap:(NSButton*)sender{
 if(settingsBusy)return;
 int mode=(int)sender.tag;BOOL on=mode==1;
 NSMutableData *pw=nil;
 if(mode){
  NSAlert *a=[NSAlert new];a.messageText=on?@"BenQ Switch を有効にしますか？":@"BenQ Switch を無効にしますか？";
  NSString *desc=on?@"ログイン時の起動と Linux の起動時権限設定を有効にします。":@"両端末の自動設定を停止し、アプリを終了します。本体とキー設定は残ります。現在の制御権限は Linux の再起動まで残ります。";
  a.informativeText=[desc stringByAppendingString:@"\n\nLinuxの sudo パスワードを入力してください。SSH 経由で使用し、保存しません。"];
  NSSecureTextField *field=[[NSSecureTextField alloc]initWithFrame:NSMakeRect(0,0,320,26)];field.placeholderString=@"Linux のパスワード";a.accessoryView=field;
  [a addButtonWithTitle:on?@"有効にする":@"無効にする"];[a addButtonWithTitle:@"キャンセル"];a.window.initialFirstResponder=field;
  if([a runModal]!=NSAlertFirstButtonReturn||!field.stringValue.length)return;
  pw=[[[field.stringValue stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];field.stringValue=@"";
 }
 settingsBusy=YES;enable.enabled=disable.enabled=refresh.enabled=NO;
 hostLabel.stringValue=localStatus();remoteLabel.stringValue=@"確認中…";
 note.stringValue=mode?@"設定を変更しています。完了までお待ちください。":@"接続と設定を確認しています…";
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
  NSString *err=nil;
  if(mode){
   err=preflight();
   if(!err){
    int result=ssh(on?@"enable":@"disable",pw,NULL);
    if(result)err=result==255?@"Linux に接続できません。macOS 側は変更していません。":@"Linux の処理に失敗。パスワードと接続を確認してください。macOS 側は未変更です。";
   }
   [pw resetBytesInRange:NSMakeRange(0,pw.length)];
  }
  NSString *m=linuxStatus();
  if(mode&&!err){
   if([m isEqual:on?@"有効":@"無効"]||(!on&&[m isEqual:@"未設定"]))err=local(on);
   else err=@"Linux の変更を確認できないため、macOS 側は未変更です。";
  }
  dispatch_async(dispatch_get_main_queue(),^{
   hostLabel.stringValue=localStatus();remoteLabel.stringValue=m;
   note.stringValue=err?:(mode?(on?@"有効にしました。メニューバーから切り替えられます。":@"無効にしました。再度アプリを開くと再開できます。"):@"状態を確認しました。変更は行っていません。");
   if(mode&&!on&&!err){settingsBusy=NO;[NSApp terminate:nil];return;}
   settingsBusy=NO;enable.enabled=disable.enabled=refresh.enabled=YES;
  });
 });
}
-(void)present{
 if(w){[NSApp activateIgnoringOtherApps:YES];[w makeKeyAndOrderFront:nil];if(!settingsBusy)[self tap:refresh];return;}
 w=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,490,318) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
 w.title=@"BenQ Switch 設定";w.delegate=self;w.releasedWhenClosed=NO;
 text(@"BenQ Switch   5.1",26,257,420,36,24,YES);
 text(@"HDMI 1 と HDMI 2 の切替と自動起動を管理します。",27,230,445,23,13,NO).textColor=NSColor.secondaryLabelColor;
 text(@"macOS のログイン時起動",27,180,200,26,14,YES);hostLabel=text(@"",245,180,235,26,14,NO);
 text(@"Linux の起動時権限設定",27,144,215,26,14,YES);remoteLabel=text(@"",245,144,235,26,14,NO);
 note=text(@"",27,68,440,54,13,NO);note.textColor=NSColor.secondaryLabelColor;
 refresh=[self button:@"再確認" x:19 width:97 tag:0];disable=[self button:@"無効にする" x:193 width:133 tag:2];enable=[self button:@"有効にする" x:326 width:144 tag:1];enable.bezelColor=NSColor.controlAccentColor;
 [w center];[w makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];[self tap:refresh];
}
@end
