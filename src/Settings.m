#import <Cocoa/Cocoa.h>
static NSString *app,*agent,*res,*job;
static NSFileManager *fm;
static NSString *path(NSString *file){return [res stringByAppendingPathComponent:file];}
static BOOL exists(NSString *p){return [fm fileExistsAtPath:p];}
static BOOL matches(void){return [[NSDictionary dictionaryWithContentsOfFile:agent] isEqual:[NSDictionary dictionaryWithContentsOfFile:path(@"agent.plist")]];}
static NSArray *running(void){
 NSPredicate *p=[NSPredicate predicateWithBlock:^BOOL(NSRunningApplication *a,NSDictionary *b){return [a.bundleURL.path isEqual:app];}];
 return [[NSRunningApplication runningApplicationsWithBundleIdentifier:@"local.hdmiswitch.Switch"] filteredArrayUsingPredicate:p];
}
static int run(NSString *exe,NSArray *args,NSData *input,NSString **output){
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
 if(!cmd.length||run(@"/usr/bin/codesign",@[@"--verify",NSBundle.mainBundle.bundlePath],nil,NULL))return -1;
 return run(@"/usr/bin/ssh",@[@"-T",@"-oBatchMode=yes",@"-oStrictHostKeyChecking=yes",@"-oConnectTimeout=6",@"-oServerAliveInterval=5",@"-oServerAliveCountMax=2",@"-oForwardAgent=no",@"-oClearAllForwardings=yes",@"display-host",cmd],pw,out);
}
static NSString *remote(void){
 NSString *s=nil;if(ssh(@"status",nil,&s))return @"確認できません";
 return @{@"ENABLED":@"有効",@"DISABLED":@"無効",@"ABSENT":@"未設定",@"PARTIAL":@"一部のみ有効"}[s]?:@"状態不明";
}
static NSString *localStatus(void){
 if(exists(agent)&&!matches())return @"設定が異なります";
 if(!exists(app))return exists(agent)?@"本体なし・起動設定あり":@"未インストール";
 if(matches())return running().count?@"有効・起動中":@"有効・停止中";
 return running().count?@"起動中・自動起動なし":@"無効";
}
static NSString *preflight(void){
 if(exists(agent)&&!matches())return @"既存のログイン設定と異なるため停止しました。";
 if(exists(app)&&(![[NSBundle bundleWithPath:app].bundleIdentifier isEqual:@"local.hdmiswitch.Switch"]||run(@"/usr/bin/codesign",@[@"--verify",app],nil,NULL)))return @"本体の識別または署名の確認に失敗しました。";
 return nil;
}
static NSString *local(BOOL on){
 NSString *err=preflight();if(err)return err;
 if(on){
  for(NSString *f in @[app,agent])if(![fm createDirectoryAtPath:f.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil])return @"保存先を作成できません。";
  if(!exists(app)){
   NSString *tmp=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
   NSString *src=[tmp stringByAppendingPathComponent:@"BenQSwitch.app"];
   BOOL ok=[fm createDirectoryAtPath:tmp withIntermediateDirectories:NO attributes:nil error:nil]&&!run(@"/usr/bin/ditto",@[@"-x",@"-k",path(@"payload.zip"),tmp],nil,NULL)&&!run(@"/usr/bin/codesign",@[@"--verify",src],nil,NULL)&&[fm moveItemAtPath:src toPath:app error:nil];
   [fm removeItemAtPath:tmp error:nil];if(!ok)return @"本体の配置に失敗しました。";
  }
  if(!exists(agent)&&![fm copyItemAtPath:path(@"agent.plist") toPath:agent error:nil])return @"ログイン設定を書き込めません。";
  if(!matches()||run(@"/usr/bin/open",@[@"-g",app],nil,NULL))return @"macOS の起動に失敗しました。";
 }else{
  if(matches()){
   run(@"/bin/launchctl",@[@"bootout",job],nil,NULL);
   if(![fm removeItemAtPath:agent error:nil])return @"ログイン設定を解除できません。";
  }
  for(NSRunningApplication *a in running())[a terminate];
 }
 for(int i=0;i<30;i++){if((running().count>0)==on)return nil;usleep(100000);}
 return @"起動状態を確認できません。「再確認」を押してください。";
}
@interface Manager:NSObject<NSApplicationDelegate,NSWindowDelegate>
@end
static NSWindow *w;
static NSTextField *hostLabel,*remoteLabel,*note;
static NSButton *enable,*disable,*refresh;
static BOOL busy;
static NSTextField *text(NSString *s,int x,int y,int width,int h,int size,BOOL bold){
 NSTextField *v=[NSTextField wrappingLabelWithString:s];v.frame=NSMakeRect(x,y,width,h);
 v.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];[w.contentView addSubview:v];return v;
}
@implementation Manager
-(BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)app{return YES;}
-(NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication*)a{return busy?NSTerminateCancel:NSTerminateNow;}
-(BOOL)windowShouldClose:(NSWindow*)win{return !busy;}
-(NSButton*)button:(NSString*)title x:(int)x width:(int)width tag:(int)tag{
 NSButton *b=[NSButton buttonWithTitle:title target:self action:@selector(tap:)];b.tag=tag;b.frame=NSMakeRect(x,20,width,40);[w.contentView addSubview:b];return b;
}
-(void)tap:(NSButton*)sender{
 if(busy)return;
 int mode=(int)sender.tag;BOOL on=mode==1;
 NSMutableData *pw=nil;
 if(mode){
  NSAlert *a=[NSAlert new];a.messageText=on?@"BenQ Switch を有効にしますか？":@"BenQ Switch を無効にしますか？";
  NSString *desc=on?@"必要なら本体を配置し、常駐と両端末の自動設定を有効にします。":@"常駐と両端末の自動設定を停止します。本体とキー設定は残ります。現在の制御権限は Linux の再起動まで残ります。";
  a.informativeText=[desc stringByAppendingString:@"\n\nLinuxの sudo パスワードを入力してください。SSH 経由で使用し、保存しません。"];
  NSSecureTextField *field=[[NSSecureTextField alloc]initWithFrame:NSMakeRect(0,0,320,26)];field.placeholderString=@"Linux のパスワード";a.accessoryView=field;
  [a addButtonWithTitle:on?@"有効にする":@"無効にする"];[a addButtonWithTitle:@"キャンセル"];a.window.initialFirstResponder=field;
  if([a runModal]!=NSAlertFirstButtonReturn||!field.stringValue.length)return;
  pw=[[[field.stringValue stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];field.stringValue=@"";
 }
 busy=YES;enable.enabled=disable.enabled=refresh.enabled=NO;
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
  NSString *m=remote();
  if(mode&&!err){
   if([m isEqual:on?@"有効":@"無効"]||(!on&&[m isEqual:@"未設定"]))err=local(on);
   else err=@"Linux の変更を確認できないため、macOS 側は未変更です。";
  }
  dispatch_async(dispatch_get_main_queue(),^{
   hostLabel.stringValue=localStatus();remoteLabel.stringValue=m;
   note.stringValue=err?:(mode?(on?@"有効にしました。メニューバーから切り替えられます。":@"無効にしました。この画面から再開できます。"):@"状態を確認しました。変更は行っていません。");
   busy=NO;enable.enabled=disable.enabled=refresh.enabled=YES;
  });
 });
}
-(void)applicationDidFinishLaunching:(NSNotification*)n{
 w=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,490,318) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
 w.title=@"BenQ Switch 設定";w.delegate=self;w.releasedWhenClosed=NO;
 text(@"BenQ RL2455",26,257,420,36,24,YES);
 text(@"HDMI 切替アプリと起動時の設定をまとめて管理します。",27,230,445,23,13,NO).textColor=NSColor.secondaryLabelColor;
 text(@"macOS のログイン時起動",27,180,200,26,14,YES);hostLabel=text(@"",245,180,235,26,14,NO);
 text(@"Linux の起動時権限設定",27,144,215,26,14,YES);remoteLabel=text(@"",245,144,235,26,14,NO);
 note=text(@"",27,68,440,54,13,NO);note.textColor=NSColor.secondaryLabelColor;
 refresh=[self button:@"再確認" x:19 width:97 tag:0];disable=[self button:@"無効にする" x:193 width:133 tag:2];enable=[self button:@"有効にする" x:326 width:144 tag:1];enable.bezelColor=NSColor.controlAccentColor;
 [w center];[w makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];[self tap:refresh];
}
@end
int main(int argc,char **argv){@autoreleasepool{
 signal(SIGPIPE,SIG_IGN);
 fm=NSFileManager.defaultManager;res=NSBundle.mainBundle.resourcePath;
 app=[NSHomeDirectory() stringByAppendingPathComponent:@"Applications/BenQSwitch.app"];
 agent=[NSHomeDirectory() stringByAppendingPathComponent:@"Library/LaunchAgents/local.hdmiswitch.Switch.plist"];
 job=[NSString stringWithFormat:@"gui/%d/local.hdmiswitch.Switch",getuid()];
 if(argc==2&&!strcmp(argv[1],"--test")){
  assert(exists(path(@"payload.zip")));assert(exists(path(@"agent.plist")));app=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];agent=[app stringByAppendingPathComponent:@"test.plist"];assert(!preflight());
  NSString *out=nil;assert(!run(@"/bin/cat",@[],[@"test" dataUsingEncoding:NSUTF8StringEncoding],&out)&&[out isEqual:@"test"]);
  puts("OK");return 0;
 }
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
 __attribute__((objc_precise_lifetime)) Manager *m=[Manager new];NSApp.delegate=m;[NSApp run];
}return 0;}
