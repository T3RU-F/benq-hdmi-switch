#import <objc/runtime.h>
#include "Device.h"
static NSStatusItem *item;
static NSString *status=@"左クリックで切替 · 右クリックで設定";
static NSUserDefaults *prefs;
static NSArray *names,*defaults;
static EventHotKeyRef refs[3];
static BOOL busy,recording;
static int destination(int action,int last){return action==0?(last==1?2:1):action;}
static NSString *attempts(int op,NSString *(^send)(int),BOOL wait){
 NSString *err=nil;
 for(int i=0;i<3;i++){
  if(i&&wait)usleep(i*800000);
  err=send(op);
  if(!err||[err containsString:@"権限不足"]||[err containsString:@"複数検出"])break;
 }
 return err;
}
static void show(NSString *symbol,NSString *msg){
 status=msg;item.button.toolTip=msg;
 if([symbol isEqual:@"display"]){
  NSImage *icon=[[NSImage alloc] initWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Menu" ofType:@"png"]];
  icon.size=NSMakeSize(21,21);item.button.image=icon;
 }else item.button.image=[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:msg];
 if(!item.button.image)item.button.title=@"HDMI";else item.button.title=@"";
}
static void start(int action){
 if(busy||recording)return;
 busy=YES;
 int op=destination(action,(int)[prefs integerForKey:@"last"]);
 show(@"hourglass",[names[op] stringByAppendingString:@" · 処理中"]);
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
  NSString *err=attempts(op,^NSString *(int n){return n==1?sendHDMI1():remote(n==3);},YES);
  if(!err&&op!=3)usleep(1650000);
  dispatch_async(dispatch_get_main_queue(),^{
   busy=NO;
   if(err){show(@"exclamationmark.triangle",err);NSBeep();return;}
   if(op!=3)[prefs setInteger:op forKey:@"last"];
   show(@"display",op==3?@"Linux の制御ポート利用可":op==1?@"HDMI 1 へ送信済み":@"HDMI 2 へ送信済み");
  });
 });
}
static OSStatus key(EventHandlerCallRef h,EventRef e,void *ctx){
 EventHotKeyID k;
 if(!GetEventParameter(e,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof k,NULL,&k)&&k.signature=='BQ04'&&k.id<3)start(k.id);
 return noErr;
}
static NSArray *binding(int i){
 return [prefs arrayForKey:names[i]]?:defaults[i];
}
static void unbindAll(void){
 for(int i=0;i<3;i++){if(refs[i])UnregisterEventHotKey(refs[i]);refs[i]=NULL;}
}
static BOOL bindOne(int i,NSArray *a){
 if(!a.count)return YES;
 EventHotKeyID k={'BQ04',i};
 return RegisterEventHotKey([a[0] intValue],[a[1] intValue],k,GetApplicationEventTarget(),0,&refs[i])==noErr;
}
static void bindAll(void){
 for(int i=0;i<3;i++)if(!bindOne(i,binding(i)))show(@"exclamationmark.triangle",[names[i] stringByAppendingString:@" · キー競合を確認"]);
}
static NSString *pretty(NSArray *a){
 if(!a.count)return @"未設定";
 int m=[a[1] intValue];
 return [NSString stringWithFormat:@"%@%@%@%@%@",m&controlKey?@"⌃":@"",m&optionKey?@"⌥":@"",m&shiftKey?@"⇧":@"",m&cmdKey?@"⌘":@"",a[2]];
}
static NSString *keyName(NSEvent *e){
 switch(e.keyCode){
 case 49:return @"Space";case 36:return @"Return";case 48:return @"Tab";
 case 51:return @"Delete";case 123:return @"←";case 124:return @"→";case 125:return @"↓";case 126:return @"↑";
 }
 NSString *s=[e charactersByApplyingModifiers:0].uppercaseString;
 if(s.length&&[s characterAtIndex:0]>=NSF1FunctionKey&&[s characterAtIndex:0]<=NSF20FunctionKey)
 return [NSString stringWithFormat:@"F%d",[s characterAtIndex:0]-NSF1FunctionKey+1];
 return s.length?s:[NSString stringWithFormat:@"Key %d",e.keyCode];
}
static NSURL *settingsURL(void){
 for(NSString *base in @[[NSHomeDirectory() stringByAppendingPathComponent:@"Applications"],@"/Applications"]){
  NSURL *u=[NSURL fileURLWithPath:[base stringByAppendingPathComponent:@"BenQSettings.app"] isDirectory:YES];
  NSBundle *bundle=[NSBundle bundleWithURL:u];
  if([bundle.bundleIdentifier isEqual:@"local.hdmiswitch.Settings"] && [[NSFileManager defaultManager] isExecutableFileAtPath:bundle.executablePath])return u;
 }
 return nil;
}
static NSString *settingsTitle=@"BenQ Switch 設定を開く";
@interface App:NSObject<NSApplicationDelegate>
@end
@implementation App
-(void)configure:(NSMenuItem*)sender{
 int i=(int)sender.tag;
 recording=YES;unbindAll();
 [NSApp activateIgnoringOtherApps:YES];
 NSAlert *a=[NSAlert new];a.messageText=names[i];
 a.informativeText=@"⌘・⌥・⌃ のいずれかとキーを押してください。\nF1〜F20 は単独でも登録できます。Esc でキャンセル。";
 [a addButtonWithTitle:@"キャンセル"];[a addButtonWithTitle:@"解除"];[a addButtonWithTitle:@"初期値"];
 __block NSArray *choice=nil;
 id monitor=[NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e){
  if(e.keyCode==53){[NSApp stopModal];return nil;}
  NSEventModifierFlags f=e.modifierFlags;
  int m=(f&NSEventModifierFlagControl?controlKey:0)|(f&NSEventModifierFlagCommand?cmdKey:0)|(f&NSEventModifierFlagOption?optionKey:0)|(f&NSEventModifierFlagShift?shiftKey:0);
  NSString *s=keyName(e);
  if(!(m&(controlKey|cmdKey|optionKey))&&!([s hasPrefix:@"F"]&&s.length>1&&[[s substringFromIndex:1] intValue]>0)){NSBeep();return nil;}
  choice=@[@(e.keyCode),@(m),s];[NSApp stopModal];return nil;
 }];
 NSInteger answer=[a runModal];[NSEvent removeMonitor:monitor];
 if(answer==NSAlertSecondButtonReturn)choice=@[];
 if(answer==NSAlertThirdButtonReturn)choice=defaults[i];
 if(choice){
  BOOL ok=YES;
  for(int j=0;j<3;j++)if(i!=j&&choice.count&&binding(j).count&&[binding(j)[0] isEqual:choice[0]]&&[binding(j)[1] isEqual:choice[1]])ok=NO;
  if(ok&&bindOne(i,choice)){
   [prefs setObject:choice forKey:names[i]];unbindAll();
   show(@"display",[NSString stringWithFormat:@"%@ · %@",names[i],pretty(choice)]);
  }else{
   NSAlert *warn=[NSAlert new];warn.messageText=@"このキーは登録できません。別の組み合わせをお試しください。";[warn runModal];
  }
 }
 recording=NO;bindAll();
}
-(void)operate:(NSMenuItem*)s{start((int)s.tag);}
-(void)settingsError:(NSString*)message{
 [NSApp activateIgnoringOtherApps:YES];
 NSAlert *a=[NSAlert new];a.messageText=@"BenQ Switch 設定を開けません";a.informativeText=message;[a runModal];
}
-(void)openSettings:(id)sender{
 NSURL *url=settingsURL();
 if(!url){[self settingsError:@"アプリケーションフォルダに BenQSettings.app があるか確認してください。"];return;}
 NSWorkspaceOpenConfiguration *cfg=[NSWorkspaceOpenConfiguration configuration];cfg.activates=YES;cfg.createsNewApplicationInstance=NO;
 [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:cfg completionHandler:^(NSRunningApplication *app,NSError *error){
  if(error)dispatch_async(dispatch_get_main_queue(),^{[self settingsError:error.localizedDescription];});
 }];
}
-(void)clicked:(id)sender{
 NSEvent *e=NSApp.currentEvent;
 if(e.type!=NSEventTypeRightMouseUp&&!(e.modifierFlags&NSEventModifierFlagControl)){start(0);return;}
 [[self buildMenu] popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,NSMaxY(item.button.bounds)) inView:item.button];
}
-(NSMenu*)buildMenu{
 NSMenu *menu=[NSMenu new];
 [menu addItemWithTitle:status action:nil keyEquivalent:@""];
 [menu addItem:NSMenuItem.separatorItem];
 for(int i=0;i<4;i++){
  NSString *txt=i==3?names[i]:[NSString stringWithFormat:@"%@      %@",names[i],pretty(binding(i))];
  NSMenuItem *x=[menu addItemWithTitle:txt action:@selector(operate:) keyEquivalent:@""];x.target=self;x.tag=i;
 }
 NSMenu *sub=[NSMenu new];
 for(int i=0;i<3;i++){
  NSMenuItem *x=[sub addItemWithTitle:names[i] action:@selector(configure:) keyEquivalent:@""];x.target=self;x.tag=i;
 }
 [menu addItem:NSMenuItem.separatorItem];
 [menu addItemWithTitle:settingsTitle action:@selector(openSettings:) keyEquivalent:@""].target=self;
 [menu addItemWithTitle:@"ショートカット設定" action:nil keyEquivalent:@""].submenu=sub;
 [menu addItemWithTitle:@"BenQ Switch を終了" action:@selector(terminate:) keyEquivalent:@""].target=NSApp;
 return menu;
}
-(void)applicationDidFinishLaunching:(NSNotification*)n{
 item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
 item.button.target=self;item.button.action=@selector(clicked:);
 [item.button sendActionOn:NSEventMaskLeftMouseUp|NSEventMaskRightMouseUp];
 show(@"display",status);
 EventTypeSpec type={kEventClassKeyboard,kEventHotKeyPressed};
 if(InstallApplicationEventHandler(key,1,&type,NULL,NULL))show(@"exclamationmark.triangle",@"キー登録に失敗");
 else bindAll();
}
@end
int main(int argc,char **argv){@autoreleasepool{
 names=@[@"交互切替",@"HDMI 1 に切替",@"HDMI 2 に切替",@"HDMI 1 側の診断"];
 NSNumber *mods=@(controlKey|optionKey);
 defaults=@[@[@(kVK_ANSI_0),mods,@"0"],@[@(kVK_ANSI_1),mods,@"1"],@[@(kVK_ANSI_2),mods,@"2"]];
 if(argc==2&&!strcmp(argv[1],"--settings-test")){
  if(!settingsURL())return 1;
  puts(settingsURL().path.UTF8String);return 0;
 }
 if(argc==2&&!strcmp(argv[1],"--menu-test")){
  [NSApplication sharedApplication];
  App *delegate=[App new]; NSMenu *menu=[delegate buildMenu];
  NSMenuItem *entry=[menu itemWithTitle:settingsTitle];
  assert(entry && entry.target==delegate && sel_isEqual(entry.action,@selector(openSettings:)));
  assert([menu itemWithTitle:@"ショートカット設定"].submenu.numberOfItems==3);
  assert(settingsURL());puts(settingsURL().path.UTF8String);return 0;
 }
 if(argc==2&&!strcmp(argv[1],"--test")){
  assert(destination(0,0)==1&&destination(0,1)==2&&destination(0,2)==1&&destination(2,2)==2);
  __block int tries=0;
  assert(!attempts(2,^NSString *(int op){assert(op==2);return ++tries==3?nil:@"timeout";},NO)&&tries==3);
  tries=0;assert(attempts(1,^NSString *(int op){tries++;return @"権限不足";},NO)&&tries==1);
  puts("OK");return 0;
 }
 prefs=NSUserDefaults.standardUserDefaults;
 NSArray *old=[NSBundle.mainBundle objectForInfoDictionaryKey:@"PreviousHotkeyNames"];
 for(int i=0;i<3 && i<old.count;i++){
  if(![prefs objectForKey:names[i]] && [prefs arrayForKey:old[i]])[prefs setObject:[prefs arrayForKey:old[i]] forKey:names[i]];
 }
 [NSApplication sharedApplication];[NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
 __attribute__((objc_precise_lifetime)) App *app=[App new];NSApp.delegate=app;[NSApp run];
}return 0;}
