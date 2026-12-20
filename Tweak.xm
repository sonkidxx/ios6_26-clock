#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreText/CoreText.h>
#import <objc/runtime.h>
#import <objc/message.h>

// ---------- Настройки внешнего вида ----------
#define CLOCK_WIDTH       180.0f   // ширина блока цифр (pt), меньше = уже
#define CLOCK_HEIGHT      300.0f   // высота цифр (pt), больше = выше
#define CLOCK_TOP         62.0f    // верх цифр от верха экрана (pt)
#define CLOCK_STROKE      2.2f     // толщина линий цифр (pt), одинакова во все стороны
#define CLOCK_ALPHA       0.60f    // прозрачность цифр
#define CLOCK_FONT_NAME   @"HelveticaNeue-UltraLight"
#define DATE_CENTER_Y     46.0f    // центр даты (pt)
#define DATE_FONT_SIZE    18.0f
#define HIDE_BARS_MAX_Y   140.0f   // в этой верхней зоне прячем тёмные панели

// Жест разблокировки (свайп вверх от нижнего края)
#define GESTURE_ZONE      90.0f    // высота зоны старта жеста снизу (pt)
#define UNLOCK_DISTANCE   70.0f    // сколько пройти вверх (pt)
#define SHOW_HOME_BAR     1        // 1 = рисовать белую полоску внизу
#define HIDE_SLIDER       0        // 1 = прятать "slide to unlock" (включайте, когда жест уже работает!)
// ---------------------------------------------

#define TAG_TIME 0x26C10C
#define TAG_DATE 0x26C10D

// ---------- Лог в файл (для диагностики) ----------
static void iOS26Log(NSString *line) {
	NSLog(@"[iOS26Clock] %@", line);
	NSString *path = @"/var/mobile/iOS26Clock_log.txt";
	NSString *old = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
	NSString *all = old ? [old stringByAppendingFormat:@"%@\n", line] : [NSString stringWithFormat:@"%@\n", line];
	[all writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

// ---------- Контур текста из шрифта ----------
static CGPathRef iOS26CreateTextPath(NSString *s) {
	CTFontRef font = CTFontCreateWithName((CFStringRef)CLOCK_FONT_NAME, 200.0f, NULL);
	if (!font) return NULL;
	CGMutablePathRef path = CGPathCreateMutable();
	CGFloat x = 0.0f;
	NSUInteger n = [s length];
	for (NSUInteger i = 0; n > i; i++) {
		UniChar ch = [s characterAtIndex:i];
		CGGlyph glyph = 0;
		if (!CTFontGetGlyphsForCharacters(font, &ch, &glyph, 1)) continue;
		CGPathRef gp = CTFontCreatePathForGlyph(font, glyph, NULL);
		if (gp) {
			CGAffineTransform t = CGAffineTransformMakeTranslation(x, 0.0f);
			CGPathAddPath(path, &t, gp);
			CGPathRelease(gp);
		}
		CGSize adv = CGSizeZero;
		CTFontGetAdvancesForGlyphs(font, (CTFontOrientation)0, &glyph, &adv, 1);
		x += adv.width;
	}
	CFRelease(font);
	return path;
}

// ---------- Вью часов: слой CAShapeLayer ----------
@interface iOS26ClockView : UIView {
	NSString *_text;
}
- (void)setClockText:(NSString *)s;
@end

@implementation iOS26ClockView

+ (Class)layerClass {
	return [CAShapeLayer class];
}

- (id)initWithFrame:(CGRect)frame {
	self = [super initWithFrame:frame];
	if (self) {
		self.backgroundColor = [UIColor clearColor];
		self.userInteractionEnabled = NO;
		CAShapeLayer *sl = (CAShapeLayer *)self.layer;
		sl.fillColor = [UIColor whiteColor].CGColor;
		sl.strokeColor = [UIColor whiteColor].CGColor;
		sl.lineWidth = CLOCK_STROKE;
		sl.lineJoin = kCALineJoinRound;
	}
	return self;
}

- (void)dealloc {
	[_text release];
	[super dealloc];
}

- (void)setClockText:(NSString *)s {
	if (_text && [_text isEqualToString:s]) return;
	[_text release];
	_text = [s copy];

	// Масштаб считаем по эталону "00:00", чтобы цифры не прыгали при смене времени
	static BOOL ready = NO;
	static CGFloat sx = 1.0f;
	static CGFloat sy = 1.0f;
	static CGFloat refMinY = 0.0f;
	if (!ready) {
		CGPathRef ref = iOS26CreateTextPath(@"00:00");
		if (ref) {
			CGRect rb = CGPathGetBoundingBox(ref);
			if (rb.size.width > 1.0f && rb.size.height > 1.0f) {
				sx = CLOCK_WIDTH / rb.size.width;
				sy = CLOCK_HEIGHT / rb.size.height;
				refMinY = rb.origin.y;
				ready = YES;
			}
			CGPathRelease(ref);
		}
	}

	CGPathRef raw = iOS26CreateTextPath(s);
	if (!raw) return;
	CGRect bb = CGPathGetBoundingBox(raw);
	CGFloat tx = (CLOCK_WIDTH - bb.size.width * sx) / 2.0f - bb.origin.x * sx;
	CGAffineTransform t = CGAffineTransformMake(sx, 0.0f, 0.0f, -sy, tx, CLOCK_HEIGHT + refMinY * sy);
	CGPathRef fit = CGPathCreateCopyByTransformingPath(raw, &t);
	if (fit) {
		((CAShapeLayer *)self.layer).path = fit;
		CGPathRelease(fit);
	}
	CGPathRelease(raw);
}

@end

// ---------- Обновление времени и даты ----------
static void iOS26Refresh(iOS26ClockView *clock, UILabel *dateLabel) {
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
	[clock setClockText:[tf stringFromDate:now]];

	NSString *dfmt = [NSDateFormatter dateFormatFromTemplate:@"EEEdMMM" options:0 locale:loc];
	[df setLocale:loc];
	[df setDateFormat:dfmt];
	NSString *d = [df stringFromDate:now];
	if (![dateLabel.text isEqualToString:d]) dateLabel.text = d;
}

// ---------- Разблокировка ----------
static void iOS26Unlock(void) {
	id ac = (id)objc_getClass("SBAwayController");
	SEL sharedSel = NSSelectorFromString(@"sharedAwayController");
	if (!ac || ![ac respondsToSelector:sharedSel]) {
		iOS26Log(@"unlock: SBAwayController/sharedAwayController not found");
		return;
	}
	id away = [ac performSelector:sharedSel];

	BOOL protectedPw = NO;
	id dlc = (id)objc_getClass("SBDeviceLockController");
	SEL dlcSel = NSSelectorFromString(@"sharedController");
	if (dlc && [dlc respondsToSelector:dlcSel]) {
		id inst = [dlc performSelector:dlcSel];
		SEL ipSel = NSSelectorFromString(@"isPasswordProtected");
		if (inst && [inst respondsToSelector:ipSel]) {
			protectedPw = ((BOOL (*)(id, SEL))objc_msgSend)(inst, ipSel);
		}
	}

	SEL unlockSel = NSSelectorFromString(@"unlockWithSound:");
	SEL attemptSel = NSSelectorFromString(@"attemptUnlock");

	if (!protectedPw && [away respondsToSelector:unlockSel]) {
		iOS26Log(@"unlock: unlockWithSound:");
		((void (*)(id, SEL, BOOL))objc_msgSend)(away, unlockSel, YES);
	} else if ([away respondsToSelector:attemptSel]) {
		iOS26Log(@"unlock: attemptUnlock");
		((void (*)(id, SEL))objc_msgSend)(away, attemptSel);
	} else {
		iOS26Log([NSString stringWithFormat:@"unlock: no suitable method (passwordProtected=%d)", (int)protectedPw]);
	}
}

// ---------- Жест свайпа вверх ----------
@interface iOS26Gesture : NSObject {
	UIView *_indicator;
}
- (void)setIndicator:(UIView *)v;
- (void)handlePan:(UIPanGestureRecognizer *)g;
@end

@implementation iOS26Gesture

- (void)setIndicator:(UIView *)v {
	_indicator = v;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch {
	CGPoint p = [touch locationInView:g.view];
	return (p.y >= g.view.bounds.size.height - GESTURE_ZONE);
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
	CGPoint v = [(UIPanGestureRecognizer *)g velocityInView:g.view];
	return (0.0f > v.y && fabsf(v.y) > fabsf(v.x));
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
	return YES;
}

- (void)resetIndicator {
	UIView *ind = _indicator;
	if (!ind) return;
	[UIView animateWithDuration:0.2 animations:^{
		ind.transform = CGAffineTransformIdentity;
	}];
}

- (void)handlePan:(UIPanGestureRecognizer *)g {
	CGFloat ty = [g translationInView:g.view].y;
	if (ty > 0.0f) ty = 0.0f;

	if (g.state == UIGestureRecognizerStateChanged) {
		_indicator.transform = CGAffineTransformMakeTranslation(0.0f, ty * 0.6f);
	} else if (g.state == UIGestureRecognizerStateEnded) {
		CGFloat vy = [g velocityInView:g.view].y;
		if (-UNLOCK_DISTANCE >= ty || -600.0f >= vy) {
			iOS26Unlock();
		}
		[self resetIndicator];
	} else if (g.state == UIGestureRecognizerStateCancelled || g.state == UIGestureRecognizerStateFailed) {
		[self resetIndicator];
	}
}

@end

static iOS26Gesture *gGesture = nil;

static void iOS26AttachGesture(UIWindow *win) {
	if (!win) return;
	if (!gGesture) gGesture = [[iOS26Gesture alloc] init];

	for (UIGestureRecognizer *g in win.gestureRecognizers) {
		if ([g.delegate isKindOfClass:[iOS26Gesture class]]) return;
	}

	UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:gGesture action:@selector(handlePan:)];
	pan.delegate = (id)gGesture;
	pan.cancelsTouchesInView = NO;
	pan.delaysTouchesBegan = NO;
	pan.delaysTouchesEnded = NO;
	[win addGestureRecognizer:pan];
	[pan release];

#if SHOW_HOME_BAR
	CGRect wb = win.bounds;
	UIView *ind = [[UIView alloc] initWithFrame:CGRectMake((wb.size.width - 134.0f) / 2.0f, wb.size.height - 14.0f, 134.0f, 5.0f)];
	ind.backgroundColor = [UIColor colorWithWhite:1.0f alpha:0.85f];
	ind.layer.cornerRadius = 2.5f;
	ind.userInteractionEnabled = NO;
	ind.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
	[win addSubview:ind];
	[gGesture setIndicator:ind];
	[ind release];
#endif

	iOS26Log(@"gesture attached");
}

// ---------- Прячем тёмные панели сверху ----------
static void iOS26Sweep(UIView *v, UIView *host, int depth) {
	if (depth > 8) return;
	for (UIView *s in v.subviews) {
		if (s == host) continue;
		if ([host isDescendantOfView:s]) {
			iOS26Sweep(s, host, depth + 1);
			continue;
		}
		CGRect f = [s convertRect:s.bounds toView:nil];
		BOOL wide = (f.size.width >= 300.0f);
		BOOL shortv = (HIDE_BARS_MAX_Y >= f.size.height);
		BOOL top = (HIDE_BARS_MAX_Y >= CGRectGetMaxY(f));
		if (wide && shortv && top) {
			s.hidden = YES;
			continue;
		}
		iOS26Sweep(s, host, depth + 1);
	}
}

#if HIDE_SLIDER
static void iOS26HideSliderIn(UIView *v, int depth) {
	if (depth > 8) return;
	for (UIView *s in v.subviews) {
		NSString *name = NSStringFromClass([s class]);
		if ([name rangeOfString:@"LockBar"].location != NSNotFound) {
			s.hidden = YES;
			s.alpha = 0.0f;
			continue;
		}
		iOS26HideSliderIn(s, depth + 1);
	}
}
#endif

static void iOS26HideBars(UIView *host) {
	host.backgroundColor = [UIColor clearColor];
	host.opaque = NO;
	host.layer.contents = nil;

	// Чистые слои без вью (фон мог быть нарисован слоем)
	for (CALayer *l in host.layer.sublayers) {
		if (![l.delegate isKindOfClass:[UIView class]]) l.hidden = YES;
	}

	UIView *root = host.window;
	if (!root) {
		root = host;
		while (root.superview) root = root.superview;
	}
	iOS26Sweep(root, host, 0);

#if HIDE_SLIDER
	iOS26HideSliderIn(root, 0);
#endif
}

// ---------- Таймер и дамп иерархии ----------
@interface iOS26Ticker : NSObject
+ (void)tick:(NSTimer *)timer;
+ (void)dump:(NSTimer *)timer;
@end

@implementation iOS26Ticker
+ (void)tick:(NSTimer *)timer {
	NSArray *items = [timer userInfo];
	iOS26ClockView *c = [items objectAtIndex:0];
	UILabel *d = [items objectAtIndex:1];
	if (!c.superview) { [timer invalidate]; return; }
	iOS26Refresh(c, d);
}
+ (void)dump:(NSTimer *)timer {
	UIView *root = [timer userInfo];
	SEL rd = NSSelectorFromString(@"recursiveDescription");
	if ([root respondsToSelector:rd]) {
		NSString *desc = [root performSelector:rd];
		[desc writeToFile:@"/var/mobile/iOS26Clock_dump.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
		iOS26Log(@"view dump written");
	}
}
@end

// ---------- Хук экрана блокировки ----------
%hook SBAwayDateView

- (void)drawRect:(CGRect)rect {
}

- (void)layoutSubviews {
	%orig;

	UIView *host = (UIView *)self;
	host.clipsToBounds = NO;

	iOS26ClockView *clock = (iOS26ClockView *)[host viewWithTag:TAG_TIME];
	UILabel *dateLabel = (UILabel *)[host viewWithTag:TAG_DATE];

	if (!clock || !dateLabel) {
		clock = [[[iOS26ClockView alloc] initWithFrame:CGRectMake(0, 0, CLOCK_WIDTH, CLOCK_HEIGHT)] autorelease];
		clock.tag = TAG_TIME;

		UIFont *df = [UIFont fontWithName:@"HelveticaNeue-Light" size:DATE_FONT_SIZE];
		if (!df) df = [UIFont systemFontOfSize:DATE_FONT_SIZE];
		dateLabel = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
		dateLabel.tag = TAG_DATE;
		dateLabel.backgroundColor = [UIColor clearColor];
		dateLabel.textColor = [UIColor whiteColor];
		dateLabel.textAlignment = NSTextAlignmentCenter;
		dateLabel.font = df;
		dateLabel.userInteractionEnabled = NO;

		[host addSubview:clock];
		[host addSubview:dateLabel];

		iOS26Refresh(clock, dateLabel);

		[NSTimer scheduledTimerWithTimeInterval:1.0
		                                 target:[iOS26Ticker class]
		                               selector:@selector(tick:)
		                               userInfo:[NSArray arrayWithObjects:clock, dateLabel, nil]
		                                repeats:YES];
	}

	// Прячем оригинальные часы и дату
	for (UIView *sub in host.subviews) {
		if (sub.tag == TAG_TIME || sub.tag == TAG_DATE) continue;
		sub.hidden = YES;
		sub.alpha = 0.0f;
	}

	iOS26HideBars(host);

	CGFloat w = [UIScreen mainScreen].bounds.size.width;
	CGPoint origin = host.window ? [host convertPoint:CGPointZero toView:nil] : CGPointZero;
	CGFloat localX = w / 2.0f - origin.x;

	clock.frame = CGRectMake(localX - CLOCK_WIDTH / 2.0f, CLOCK_TOP - origin.y, CLOCK_WIDTH, CLOCK_HEIGHT);
	clock.alpha = CLOCK_ALPHA;
	clock.hidden = NO;

	dateLabel.transform = CGAffineTransformIdentity;
	dateLabel.bounds = CGRectMake(0, 0, w, 24.0f);
	dateLabel.center = CGPointMake(localX, DATE_CENTER_Y - origin.y);
	dateLabel.alpha = 0.9f;
	dateLabel.hidden = NO;

	[host bringSubviewToFront:clock];
	[host bringSubviewToFront:dateLabel];

	if (host.window) {
		iOS26AttachGesture(host.window);

		static BOOL dumped = NO;
		if (!dumped) {
			dumped = YES;
			[NSTimer scheduledTimerWithTimeInterval:2.0
			                                 target:[iOS26Ticker class]
			                               selector:@selector(dump:)
			                               userInfo:host.window
			                                repeats:NO];
		}
	}
}

%end
