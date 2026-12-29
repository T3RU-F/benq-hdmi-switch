#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
static CGContextRef c;
static void color(int rgb){
 CGContextSetRGBFillColor(c,((rgb>>16)&255)/255.,((rgb>>8)&255)/255.,(rgb&255)/255.,1);
}
static void label(NSString *s,CGFloat y,int size,NSString *font,int rgb){
 CTFontRef f=CTFontCreateWithName((__bridge CFStringRef)font,size,NULL);
 NSDictionary *attrs=@{(__bridge id)kCTFontAttributeName:(__bridge id)f,(__bridge id)kCTForegroundColorFromContextAttributeName:@YES};
 CTLineRef line=CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)[[NSAttributedString alloc]initWithString:s attributes:attrs]);
 double w=CTLineGetTypographicBounds(line,NULL,NULL,NULL);
 color(rgb);CGContextSetTextPosition(c,320-w/2,380-y);CTLineDraw(line,c);
 CFRelease(line);CFRelease(f);
}
int main(){@autoreleasepool{
 CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 c=CGBitmapContextCreate(NULL,1280,760,8,0,space,kCGImageAlphaPremultipliedLast);
 CGContextScaleCTM(c,2,2);
 CGFloat colors[]={.985,.993,1,1, .885,.923,1,1};
 CGGradientRef grad=CGGradientCreateWithColorComponents(space,colors,NULL,2);
 CGContextDrawLinearGradient(c,grad,CGPointMake(320,380),CGPointMake(320,0),0);
 label(@"BenQ Switch",64,32,@"HelveticaNeue-Bold",0x122450);
 label(@"Drag BenQSwitch to Applications to install.",98,17,@"HelveticaNeue-Medium",0x354775);
 CGContextSetRGBStrokeColor(c,0.15,0.34,0.92,1);
 CGContextSetLineWidth(c,7);CGContextSetLineCap(c,kCGLineCapRound);CGContextSetLineJoin(c,kCGLineJoinRound);
 CGContextMoveToPoint(c,270,180);CGContextAddLineToPoint(c,370,180);CGContextMoveToPoint(c,350,200);CGContextAddLineToPoint(c,370,180);CGContextAddLineToPoint(c,350,160);CGContextStrokePath(c);
 label(@"After copying, open BenQSwitch from Applications.",343,14,@"HelveticaNeue",0x425881);
 CGImageRef img=CGBitmapContextCreateImage(c);
 NSURL *u=[NSURL fileURLWithPath:@"background.png"];
 CGImageDestinationRef dest=CGImageDestinationCreateWithURL((__bridge CFURLRef)u,CFSTR("public.png"),1,NULL);
 CGImageDestinationAddImage(dest,img,(__bridge CFDictionaryRef)@{(__bridge id)kCGImagePropertyDPIWidth:@144,(__bridge id)kCGImagePropertyDPIHeight:@144});
 return !CGImageDestinationFinalize(dest);
}}
