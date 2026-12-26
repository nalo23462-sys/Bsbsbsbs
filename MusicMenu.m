// language: Objective-C, file: MusicMenu.m, target: Discord iOS 18
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>

extern void dt_reload_settings(void);

static NSString * const kSuite = @"com.janicord.discordtweak";
static UIWindow *g_menuWindow = nil;

@interface DTMenuVC : UIViewController
@property (nonatomic, strong) NSUserDefaults *d;
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UISlider *> *sliders;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UILabel *> *vals;
@end

@implementation DTMenuVC

- (void)viewDidLoad {
    [super viewDidLoad];
    self.d = [[NSUserDefaults alloc] initWithSuiteName:kSuite];
    self.sliders = [NSMutableDictionary dictionary];
    self.vals = [NSMutableDictionary dictionary];

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(20, 100, 52, 52);
    btn.backgroundColor = [UIColor colorWithRed:0.94 green:0.67 blue:0.99 alpha:0.92];
    btn.layer.cornerRadius = 10;
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [btn setTitle:@"DT" forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    [btn addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:btn];

    self.panel = [[UIView alloc] initWithFrame:CGRectMake(82, 80, 290, 460)];
    self.panel.backgroundColor = [UIColor colorWithRed:0 green:0 blue:0 alpha:0.88];
    self.panel.layer.cornerRadius = 10;
    self.panel.layer.borderColor = [UIColor colorWithWhite:0.2 alpha:1].CGColor;
    self.panel.layer.borderWidth = 1;
    self.panel.hidden = YES;
    [self.view addSubview:self.panel];

    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.panel.bounds];
    scroll.contentSize = CGSizeMake(290, 620);
    [self.panel addSubview:scroll];

    CGFloat y = 14;
    y = [self addToggleTo:scroll title:@"Enabled" key:@"enabled" defaultVal:YES y:y];
    y = [self addSliderTo:scroll title:@"Master" key:@"master" min:0 max:4 def:1.0 y:y];
    y = [self addSliderTo:scroll title:@"Preamp" key:@"preamp" min:0 max:4 def:1.0 y:y];
    y = [self addSliderTo:scroll title:@"Reverb" key:@"reverb" min:0 max:1 def:0.0 y:y];
    y = [self addSliderTo:scroll title:@"Room" key:@"room" min:0 max:1 def:0.5 y:y];
    y = [self addSliderTo:scroll title:@"Music Vol" key:@"music_volume" min:0 max:4 def:1.0 y:y];
    for (int i = 0; i < 10; i++) {
        NSString *k = [NSString stringWithFormat:@"eq%d", i];
        y = [self addSliderTo:scroll title:[NSString stringWithFormat:@"EQ %d", i] key:k min:-15 max:15 def:0.0 y:y];
    }

    UIButton *reset = [UIButton buttonWithType:UIButtonTypeSystem];
    reset.frame = CGRectMake(14, y + 8, 262, 36);
    reset.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1];
    reset.layer.cornerRadius = 6;
    reset.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [reset setTitle:@"RESET" forState:UIControlStateNormal];
    [reset setTitleColor:[UIColor colorWithRed:0.94 green:0.67 blue:0.99 alpha:1] forState:UIControlStateNormal];
    [reset addTarget:self action:@selector(resetAll) forControlEvents:UIControlEventTouchUpInside];
    [scroll addSubview:reset];
    scroll.contentSize = CGSizeMake(290, y + 60);
}

- (void)togglePanel {
    self.panel.hidden = !self.panel.hidden;
}

- (CGFloat)addToggleTo:(UIView *)parent title:(NSString *)title key:(NSString *)key defaultVal:(BOOL)def y:(CGFloat)y {
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, 200, 24)];
    lbl.text = title;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = [UIFont boldSystemFontOfSize:13];
    [parent addSubview:lbl];

    UISwitch *sw = [[UISwitch alloc] initWithFrame:CGRectMake(200, y - 2, 51, 31)];
    id v = [self.d objectForKey:key];
    sw.on = v ? [self.d boolForKey:key] : def;
    sw.tag = 100;
    [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
    [parent addSubview:sw];
    return y + 36;
}

- (CGFloat)addSliderTo:(UIView *)parent title:(NSString *)title key:(NSString *)key
                   min:(float)min max:(float)max def:(float)def y:(CGFloat)y {
    UILabel *lbl = [[UILabel alloc] initWithFrame:CGRectMake(14, y, 150, 18)];
    lbl.text = title;
    lbl.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    lbl.font = [UIFont systemFontOfSize:12];
    [parent addSubview:lbl];

    UILabel *val = [[UILabel alloc] initWithFrame:CGRectMake(190, y, 86, 18)];
    val.textAlignment = NSTextAlignmentRight;
    val.textColor = [UIColor colorWithRed:0.94 green:0.67 blue:0.99 alpha:1];
    val.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightBold];
    [parent addSubview:val];

    UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(14, y + 20, 262, 24)];
    sl.minimumValue = min;
    sl.maximumValue = max;
    sl.minimumTrackTintColor = [UIColor colorWithRed:0.94 green:0.67 blue:0.99 alpha:1];
    sl.maximumTrackTintColor = [UIColor colorWithWhite:0.2 alpha:1];
    id v = [self.d objectForKey:key];
    float cur = v ? [self.d floatForKey:key] : def;
    sl.value = cur;
    val.text = [NSString stringWithFormat:@"%.2f", cur];
    sl.accessibilityIdentifier = key;
    [sl addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [parent addSubview:sl];

    self.sliders[key] = sl;
    self.vals[key] = val;
    return y + 52;
}

- (void)switchChanged:(UISwitch *)sw {
    NSString *key = @"enabled";
    [self.d setBool:sw.isOn forKey:key];
    dt_reload_settings();
}

- (void)sliderChanged:(UISlider *)sl {
    NSString *key = sl.accessibilityIdentifier;
    if (!key) return;
    [self.d setFloat:sl.value forKey:key];
    self.vals[key].text = [NSString stringWithFormat:@"%.2f", sl.value];
    dt_reload_settings();
}

- (void)resetAll {
    NSArray *sliderDefs = @[@[@"master", @1.0], @[@"preamp", @1.0], @[@"reverb", @0.0],
                            @[@"room", @0.5], @[@"music_volume", @1.0],
                            @[@"eq0", @0.0], @[@"eq1", @0.0], @[@"eq2", @0.0], @[@"eq3", @0.0], @[@"eq4", @0.0],
                            @[@"eq5", @0.0], @[@"eq6", @0.0], @[@"eq7", @0.0], @[@"eq8", @0.0], @[@"eq9", @0.0]];
    for (NSArray *p in sliderDefs) {
        NSString *k = p[0];
        float v = [p[1] floatValue];
        [self.d setFloat:v forKey:k];
        self.sliders[k].value = v;
        self.vals[k].text = [NSString stringWithFormat:@"%.2f", v];
    }
    [self.d setBool:YES forKey:@"enabled"];
    for (UIView *v in self.panel.subviews) {
        if ([v isKindOfClass:[UIScrollView class]]) {
            for (UIView *sv in v.subviews) {
                if ([sv isKindOfClass:[UISwitch class]]) ((UISwitch *)sv).on = YES;
            }
        }
    }
    dt_reload_settings();
}
@end

static void dt_menu_install(void) {
    if (g_menuWindow) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 100;
        w.rootViewController = [DTMenuVC new];
        w.backgroundColor = [UIColor clearColor];
        w.hidden = NO;
        g_menuWindow = w;
    });
}

__attribute__((constructor)) static void dt_menu_ctor(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC),
                   dispatch_get_main_queue(), ^{
        dt_menu_install();
    });
}
