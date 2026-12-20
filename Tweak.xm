#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

// ---------- Настройки внешнего вида ----------
#define CLOCK_FONT_SIZE   100.0f   // базовый размер шрифта до растяжки
#define CLOCK_SCALE_X     1.15f    // растяжка по горизонтали
#define CLOCK_SCALE_Y     2.50f    // растяжка по вертикали
#define CLOCK_ALPHA       0.55f    // полупрозрачность цифр
#define CLOCK_CENTER_Y    205.0f   // центр часов (координаты экрана, pt)
#define DATE_CENTER_Y     36.0f    // центр даты (над часами)
#define DATE_FONT_SIZE    17.0f

#define TAG_TIME 0x26C10C
#define TAG_DATE 0x26C10D
// ---------------------------------------------

static void iOS26Refresh(UILabel *timeLabel, UILabel *dateLabel) {
	static NSDateFormatter *tf = nil;
	static NSDateFormatter *df = nil;
	if (!tf) tf = [[NSDateFormatter alloc] init];
	if (!df) df = [[NSDateFormatter alloc] init];

	NSLocale *loc = [NSLocale currentLocale];
	NSDate *now = [NSDate date];

	// Время: системный формат (12/24ч), без AM/PM
	NSString *tfmt = [NSDateFormatter dateFormatFromTemplate:@"jmm" options:0 locale:loc];
	tfmt = [tfmt stringByReplacingOccurrencesOfString:@"a" withString:@""];
	tfmt = [tfmt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
	[tf setLocale:loc];
	[tf setDateFormat:tfmt];
	NSString *t = [tf stringFromDate:now];
	if (![timeLabel.text isEqualToString:t]) timeLabel.text = t;

	// Дата: "Fri 8 Aug"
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
	l.textAlignment = UITextAlignmentCenter; // iOS 6 SDK
	l.font = font;
	l.userInteractionEnabled = NO;
	return [l autorelease];
}

%hook SBAwayDateView

- (void)layoutSubviews {
	%orig;

	UIView *host = (UIView *)self;
	host.clipsToBounds = NO;

	UILabel *timeLabel = (UILabel *)[host viewWithTag:TAG_TIME];
	UILabel *dateLabel = (UILabel *)[host viewWithTag:TAG_DATE];

	if (!timeLabel || !dateLabel) {
		UIFont *tf = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:CLOCK_FONT_SIZE];
		if (!tf) tf = [UIFont fontWithName:@"HelveticaNeue-Light" size:CLOCK_FONT_SIZE];
		if (!tf) tf = [UIFont systemFontOfSize:CLOCK_FONT_SIZE];

		UIFont *df = [UIFont fontWithName:@"HelveticaNeue-Light" size:DATE_FONT_SIZE];
		if (!df) df = [UIFont systemFontOfSize:DATE_FONT_SIZE];

		timeLabel = iOS26MakeLabel(TAG_TIME, tf);
		dateLabel = iOS26MakeLabel(TAG_DATE, df);
		[host addSubview:timeLabel];
		[host addSubview:dateLabel];

		iOS26Refresh(timeLabel, dateLabel);

		[NSTimer scheduledTimerWithTimeInterval:1.0
		                                 target:[iOS26Ticker class]
		                               selector:@selector(tick:)
		                               userInfo:[NSArray arrayWithObjects:timeLabel, dateLabel, nil]
		                                repeats:YES];
	}

	// Прячем оригинальные часы/дату
	for (UIView *sub in host.subviews) {
		if (sub.tag == TAG_TIME || sub.tag == TAG_DATE) continue;
		sub.hidden = YES;
		sub.alpha = 0.0f;
	}

	// Переводим экранные координаты в координаты host-вью
	CGFloat w = [UIScreen mainScreen].bounds.size.width;
	CGPoint origin = host.window ? [host convertPoint:CGPointZero toView:nil] : CGPointZero;
	CGFloat localX = w / 2.0f - origin.x;

	// Часы
	timeLabel.transform = CGAffineTransformIdentity;
	timeLabel.bounds = CGRectMake(0, 0, w / CLOCK_SCALE_X, CLOCK_FONT_SIZE * 1.25f);
	timeLabel.center = CGPointMake(localX, CLOCK_CENTER_Y - origin.y);
	timeLabel.alpha = CLOCK_ALPHA;
	timeLabel.transform = CGAffineTransformMakeScale(CLOCK_SCALE_X, CLOCK_SCALE_Y);

	// Дата
	dateLabel.transform = CGAffineTransformIdentity;
	dateLabel.bounds = CGRectMake(0, 0, w, 24.0f);
	dateLabel.center = CGPointMake(localX, DATE_CENTER_Y - origin.y);
	dateLabel.alpha = 0.9f;

	[host bringSubviewToFront:timeLabel];
	[host bringSubviewToFront:dateLabel];
}

%end
