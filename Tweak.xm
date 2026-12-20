#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

// ---------- Настройки внешнего вида ----------
#define CLOCK_FONT_SIZE   100.0f   // базовый размер шрифта
#define CLOCK_SCALE_X     0.95f    // ширина цифр (меньше = уже)
#define CLOCK_SCALE_Y     3.40f    // высота цифр (больше = выше)
#define CLOCK_STROKE      4.0f     // толщина цифр (0 = без утолщения, 6 = очень жирно)
#define CLOCK_ALPHA       0.60f    // прозрачность цифр
#define CLOCK_CENTER_Y    205.0f   // центр часов по вертикали (pt)
#define DATE_CENTER_Y     46.0f    // центр даты (над часами)
#define DATE_FONT_SIZE    18.0f
#define HIDE_BARS_MAX_Y   140.0f   // в этой верхней зоне прячем тёмные панели
// ---------------------------------------------

#define TAG_TIME 0x26C10C
#define TAG_DATE 0x26C10D

// Часы: атрибутная строка с обводкой для толщины
static void iOS26SetClockText(UILabel *label, NSString *s) {
	if ([[label.attributedText string] isEqualToString:s]) return;

	NSMutableParagraphStyle *ps = [[[NSMutableParagraphStyle alloc] init] autorelease];
	ps.alignment = NSTextAlignmentCenter;

	NSMutableDictionary *attrs = [NSMutableDictionary dictionary];
	[attrs setObject:label.font forKey:NSFontAttributeName];
	[attrs setObject:[UIColor whiteColor] forKey:NSForegroundColorAttributeName];
	[attrs setObject:ps forKey:NSParagraphStyleAttributeName];
	if (CLOCK_STROKE > 0.0f) {
		[attrs setObject:[NSNumber numberWithFloat:-CLOCK_STROKE] forKey:NSStrokeWidthAttributeName];
		[attrs setObject:[UIColor whiteColor] forKey:NSStrokeColorAttributeName];
	}

	NSAttributedString *as = [[NSAttributedString alloc] initWithString:s attributes:attrs];
	label.attributedText = as;
	[as release];
}

static void iOS26Refresh(UILabel *timeLabel, UILabel *dateLabel) {
	static NSDateFormatter *tf = nil;
	static NSDateFormatter *df = nil;
	if (!tf) tf = [[NSDateFormatter alloc] init];
	if (!df) df = [[NSDateFormatter alloc] init];

	NSLocale *loc = [NSLocale currentLocale];
	NSDate *now = [NSDate date];

	NSString *tfmt = [NSDateFormatter dateFormatFromTemplate:@"jmm" options:0 locale:loc];
	tfmt = [tfmt stringByReplacingOccurrencesOfString:@"a" withString:@""];
	tfmt = [tfmt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
	[tf setLocale:loc];
	[tf setDateFormat:tfmt];
	iOS26SetClockText(timeLabel, [tf stringFromDate:now]);

	NSString *dfmt = [NSDateFormatter dateFormatFromTemplate:@"EEEdMMM" options:0 locale:loc];
	[df setLocale:loc];
	[df setDateFormat:dfmt];
	NSString *d = [df stringFromDate:now];
	if (![dateLabel.text isEqualToString:d]) dateLabel.text = d;
}

@interface iOS26Ticker : NSObject
+ (void)tick:(NSTimer *)timer;
@end

@implementation iOS26Ticker
+ (void)tick:(NSTimer *)timer {
	NSArray *labels = [timer userInfo];
	UILabel *t = [labels objectAtIndex:0];
	UILabel *d = [labels objectAtIndex:1];
	if (!t.superview) { [timer invalidate]; return; }
	iOS26Refresh(t, d);
}
@end

static UILabel *iOS26MakeLabel(NSInteger tag, UIFont *font) {
	UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
	l.tag = tag;
	l.backgroundColor = [UIColor clearColor];
	l.textColor = [UIColor whiteColor];
	l.textAlignment = NSTextAlignmentCenter;
	l.font = font;
	l.userInteractionEnabled = NO;
	return [l autorelease];
}

// Убираем тёмные панели вокруг даты и часов
static void iOS26HideBars(UIView *host) {
	host.backgroundColor = [UIColor clearColor];
	host.opaque = NO;
	host.layer.contents = nil;

	UIView *parent = host.superview;
	if (!parent) return;

	static BOOL logged = NO;
	if (!logged) {
		logged = YES;
		NSLog(@"[iOS26Clock] host=%@ frame=%@ parent=%@",
		      NSStringFromClass([host class]), NSStringFromCGRect(host.frame),
		      NSStringFromClass([parent class]));
		for (UIView *s in parent.subviews)
			NSLog(@"[iOS26Clock]   sibling %@ frame=%@", NSStringFromClass([s class]), NSStringFromCGRect(s.frame));
	}

	for (UIView *sib in parent.subviews) {
		if (sib == host) continue;
		CGRect f = sib.frame;
		if (f.size.width >= 300.0f && f.size.height
