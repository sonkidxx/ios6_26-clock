#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>

// Подстройка внешнего вида
#define CLOCK_FONT_SIZE   110.0f
#define CLOCK_SCALE_X     1.15f
#define CLOCK_SCALE_Y     2.60f
#define CLOCK_ALPHA       0.55f
#define CLOCK_CENTER_Y    205.0f
#define DATE_CENTER_Y     30.0f

static NSString *iOS26TextOf(UIView *v) {
	if ([v respondsToSelector:@selector(text)]) {
		id t = [v performSelector:@selector(text)];
		if ([t isKindOfClass:[NSString class]]) return t;
	}
	return nil;
}

// Рекурсивно собираем все вью, у которых есть текст
static void iOS26Collect(UIView *root, NSMutableArray *out, int depth) {
	if (depth > 4) return;
	for (UIView *sub in root.subviews) {
		if (iOS26TextOf(sub).length > 0) [out addObject:sub];
		iOS26Collect(sub, out, depth + 1);
	}
}

static BOOL iOS26LooksLikeTime(NSString *s) {
	return s.length >= 3 && s.length <= 8 &&
	       [s rangeOfString:@":"].location != NSNotFound &&
	       [s rangeOfString:@" "].location == NSNotFound;
}

%hook SBAwayDateView

- (void)layoutSubviews {
	%orig;

	UIView *selfView = (UIView *)self;
	selfView.clipsToBounds = NO;
	if (selfView.superview) {
		selfView.superview.clipsToBounds = NO;
	}
	CGFloat w = selfView.bounds.size.width;

	NSMutableArray *candidates = [NSMutableArray array];
	iOS26Collect(selfView, candidates, 0);

	for (UIView *v in candidates) {
		NSString *text = iOS26TextOf(v);

		if (iOS26LooksLikeTime(text)) {
			// Часы: тонкий шрифт, растяжка по вертикали, полупрозрачность
			v.transform = CGAffineTransformIdentity;

			UIFont *font = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:CLOCK_FONT_SIZE];
			if (!font) font = [UIFont fontWithName:@"HelveticaNeue-Light" size:CLOCK_FONT_SIZE];

			if (font && [v respondsToSelector:@selector(setFont:)])
				[v performSelector:@selector(setFont:) withObject:font];
			if ([v respondsToSelector:@selector(setTextColor:)])
				[v performSelector:@selector(setTextColor:) withObject:[UIColor whiteColor]];
			if ([v respondsToSelector:@selector(setTextAlignment:)])
				((void (*)(id, SEL, NSInteger))objc_msgSend)(v, @selector(setTextAlignment:), 1); // center
			if ([v respondsToSelector:@selector(setShadowColor:)])
				[v performSelector:@selector(setShadowColor:) withObject:nil];

			v.bounds = CGRectMake(0, 0, w, CLOCK_FONT_SIZE * 1.2f);
			v.center = CGPointMake(w / 2.0f, CLOCK_CENTER_Y);
			v.alpha = CLOCK_ALPHA;
			v.transform = CGAffineTransformMakeScale(CLOCK_SCALE_X, CLOCK_SCALE_Y);
		} else {
			// Дата: над часами
			v.transform = CGAffineTransformIdentity;
			v.bounds = CGRectMake(0, 0, w, 24.0f);
			v.center = CGPointMake(w / 2.0f, DATE_CENTER_Y);
			if ([v respondsToSelector:@selector(setTextAlignment:)])
				((void (*)(id, SEL, NSInteger))objc_msgSend)(v, @selector(setTextAlignment:), 1);
		}
	}
}

%end
