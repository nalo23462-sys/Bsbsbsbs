#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const float kFreqs[10] = {80,120,250,500,1000,2000,4000,6000,10000,12000};
// Thứ tự: 10 band EQ (dB), pitch (cent), reverb %, echo %, distortion %, âm lượng
enum { kPitch = 10, kReverb, kEcho, kDist, kVolume, kCount };

@interface MenuWindow : UIWindow
@end
@implementation MenuWindow
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e {
    UIView *v = [super hitTest:p withEvent:e];
    return (v == self || v == self.rootViewController.view) ? nil : v;
}
@end

@interface MusicMenu : NSObject <UIDocumentPickerDelegate>
@property UIButton *bubble;
@property UIScrollView *panel;
@property UILabel *title;
@property NSMutableArray<UISlider *> *sliders;
@property AVAudioEngine *engine;
@property AVAudioPlayerNode *player;
@property AVAudioUnitTimePitch *pitch;
@property AVAudioUnitEQ *eq;
@property AVAudioUnitDistortion *dist;
@property AVAudioUnitDelay *echo;
@property AVAudioUnitReverb *reverb;
@property AVAudioUnitEffect *limiter;
@property AVAudioPCMBuffer *buffer;
@property UIWindow *window;
@end

@implementation MusicMenu
+ (instancetype)shared { static MusicMenu *m; static dispatch_once_t t; dispatch_once(&t, ^{ m = [self new]; }); return m; }

- (void)setupAudio {
    self.engine = [AVAudioEngine new];
    self.player = [AVAudioPlayerNode new];
    self.pitch = [AVAudioUnitTimePitch new];
    self.eq = [[AVAudioUnitEQ alloc] initWithNumberOfBands:10];
    for (int i = 0; i < 10; i++) {
        AVAudioUnitEQFilterParameters *b = self.eq.bands[i];
        b.filterType = AVAudioUnitEQFilterTypeParametric;
        b.frequency = kFreqs[i];
        b.bandwidth = 1;
        b.bypass = NO;
    }
    self.dist = [AVAudioUnitDistortion new];
    [self.dist loadFactoryPreset:AVAudioUnitDistortionPresetMultiDistortedFunk];
    self.dist.preGain = -6;
    self.echo = [AVAudioUnitDelay new];
    self.echo.delayTime = 0.25;
    self.echo.feedback = 35;
    self.reverb = [AVAudioUnitReverb new];
    [self.reverb loadFactoryPreset:AVAudioUnitReverbPresetLargeHall];
    AudioComponentDescription d = { kAudioUnitType_Effect, kAudioUnitSubType_PeakLimiter,
                                    kAudioUnitManufacturer_Apple, 0, 0 };
    self.limiter = [[AVAudioUnitEffect alloc] initWithAudioComponentDescription:d];
    for (AVAudioNode *n in [self chain]) [self.engine attachNode:n];
}

- (NSArray<AVAudioNode *> *)chain {
    return @[self.player, self.pitch, self.eq, self.dist, self.echo, self.reverb, self.limiter];
}

- (UIButton *)button:(NSString *)name action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:name forState:UIControlStateNormal];
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)attach:(UIWindow *)w {
    if (self.bubble) return;
    MenuWindow *own = [[MenuWindow alloc] initWithWindowScene:w.windowScene];
    own.frame = w.bounds;
    own.windowLevel = UIWindowLevelAlert + 1;
    own.backgroundColor = UIColor.clearColor;
    own.rootViewController = [UIViewController new];
    own.rootViewController.view.backgroundColor = UIColor.clearColor;
    own.hidden = NO;
    self.window = own;
    UIView *root = own.rootViewController.view;
    [self setupAudio];
    self.bubble = [self button:@"♫" action:@selector(toggle)];
    self.bubble.layer.zPosition = 10000;
    self.bubble.frame = CGRectMake(20, 60, 56, 56);
    self.bubble.backgroundColor = UIColor.systemIndigoColor;
    self.bubble.tintColor = UIColor.whiteColor;
    self.bubble.layer.cornerRadius = 28;
    [self.bubble addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];

    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    self.title = [UILabel new];
    self.title.text = @"☰ Chưa chọn bài";
    self.title.userInteractionEnabled = YES;
    [self.title.heightAnchor constraintEqualToConstant:36].active = YES;
    [self.title addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragPanel:)]];
    for (UIView *v in @[self.title, [self button:@"Chọn nhạc" action:@selector(pick)],
                        [self button:@"Phát / Tạm dừng" action:@selector(playPause)]])
        [stack addArrangedSubview:v];

    UISegmentedControl *presets = [[UISegmentedControl alloc] initWithItems:@[@"Gốc", @"Bass", @"Vang", @"Robot", @"Của tôi"]];
    [presets addTarget:self action:@selector(preset:) forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:presets];
    [stack addArrangedSubview:[self button:@"Lưu vào 'Của tôi'" action:@selector(save)]];

    NSArray *names = @[@"80",@"120",@"250",@"500",@"1k",@"2k",@"4k",@"6k",@"10k",@"12k",
                       @"Pitch",@"Reverb",@"Echo",@"Distort",@"Âm lượng"];
    self.sliders = [NSMutableArray new];
    for (int i = 0; i < kCount; i++) {
        UILabel *l = [UILabel new];
        l.text = names[i];
        [l.widthAnchor constraintEqualToConstant:80].active = YES;
        UISlider *s = [UISlider new];
        s.minimumValue = i < kPitch ? -12 : (i == kPitch ? -1200 : 0);
        s.maximumValue = i < kPitch ? 12 : (i == kPitch ? 1200 : (i == kVolume ? 1 : 100));
        s.value = i == kVolume ? 0.8 : 0;
        [s addTarget:self action:@selector(apply) forControlEvents:UIControlEventValueChanged];
        [self.sliders addObject:s];
        [stack addArrangedSubview:[[UIStackView alloc] initWithArrangedSubviews:@[l, s]]];
    }

    CGRect r = w.bounds;
    self.panel = [[UIScrollView alloc] initWithFrame:CGRectMake(12, 130, r.size.width - 24, MIN(r.size.height - 180, 440))];
    self.panel.backgroundColor = UIColor.secondarySystemBackgroundColor;
    self.panel.layer.cornerRadius = 16;
    self.panel.hidden = YES;
    self.panel.layer.zPosition = 9999;
    [self.panel addSubview:stack];
    UILayoutGuide *c = self.panel.contentLayoutGuide, *f = self.panel.frameLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:c.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-12],
        [stack.leadingAnchor constraintEqualToAnchor:f.leadingAnchor constant:12],
        [stack.trailingAnchor constraintEqualToAnchor:f.trailingAnchor constant:-12]]];
    [root addSubview:self.panel];
    [root addSubview:self.bubble];
    [self apply];
}

- (void)apply {
    for (int i = 0; i < 10; i++) self.eq.bands[i].gain = self.sliders[i].value;
    self.pitch.pitch = self.sliders[kPitch].value;
    self.reverb.wetDryMix = self.sliders[kReverb].value;
    self.echo.wetDryMix = self.sliders[kEcho].value;
    self.dist.wetDryMix = self.sliders[kDist].value;
    self.engine.mainMixerNode.outputVolume = self.sliders[kVolume].value;
}

- (void)preset:(UISegmentedControl *)c {
    NSMutableArray<NSNumber *> *v = [NSMutableArray new];
    for (int i = 0; i < kVolume; i++) [v addObject:@0];
    switch (c.selectedSegmentIndex) {
        case 1: v[0] = @8; v[1] = @6; v[2] = @3; break;
        case 2: v[kReverb] = @45; v[kEcho] = @20; break;
        case 3: v[kPitch] = @(-300); v[kDist] = @35; break;
        case 4: {
            NSArray *s = [NSUserDefaults.standardUserDefaults arrayForKey:@"MusicMenu.preset"];
            if (s.count != kVolume) return;
            v = [s mutableCopy];
        } break;
    }
    for (int i = 0; i < kVolume; i++) self.sliders[i].value = v[i].floatValue;
    [self apply];
}

- (void)save {
    NSMutableArray *v = [NSMutableArray new];
    for (int i = 0; i < kVolume; i++) [v addObject:@(self.sliders[i].value)];
    [NSUserDefaults.standardUserDefaults setObject:v forKey:@"MusicMenu.preset"];
}

- (void)toggle {
    self.panel.hidden = !self.panel.hidden;
}
- (void)drag:(UIPanGestureRecognizer *)g { g.view.center = [g locationInView:g.view.superview]; }

- (void)dragPanel:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.panel.superview];
    self.panel.center = CGPointMake(self.panel.center.x + t.x, self.panel.center.y + t.y);
    [g setTranslation:CGPointZero inView:self.panel.superview];
}

- (void)start {
    if (!self.buffer) return;
    if (!self.engine.running) {
        [self.player stop];
        AVAudioSession *a = AVAudioSession.sharedInstance;
        if (![a.category isEqualToString:AVAudioSessionCategoryPlayAndRecord])
            [a setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionMixWithOthers error:nil];
        [a setActive:YES error:nil];
        NSError *e = nil;
        if (![self.engine startAndReturnError:&e]) { self.title.text = e.localizedDescription; return; }
        [self.player scheduleBuffer:self.buffer atTime:nil options:AVAudioPlayerNodeBufferLoops completionHandler:nil];
    }
    [self.player play];
}

- (void)playPause { if (self.engine.running && self.player.playing) [self.player pause]; else [self start]; }

- (void)pick {
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeAudio] asCopy:YES];
    p.delegate = self;
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:p animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    AVAudioFile *file = [[AVAudioFile alloc] initForReading:urls.firstObject error:nil];
    // Nạp cả bài vào RAM để lặp, nên giới hạn 10 phút
    if (!file || file.length <= 0 || file.length > file.processingFormat.sampleRate * 600) {
        self.title.text = @"Không đọc được hoặc dài quá 10 phút"; return;
    }
    AVAudioPCMBuffer *b = [[AVAudioPCMBuffer alloc] initWithPCMFormat:file.processingFormat frameCapacity:(AVAudioFrameCount)file.length];
    if (![file readIntoBuffer:b error:nil]) { self.title.text = @"Lỗi đọc file"; return; }
    [self.player stop];
    [self.engine stop];
    self.buffer = b;
    NSArray<AVAudioNode *> *n = [self chain];
    for (NSUInteger i = 0; i < n.count; i++)
        [self.engine connect:n[i] to:(i + 1 < n.count ? n[i + 1] : self.engine.mainMixerNode) format:b.format];
    self.title.text = urls.firstObject.lastPathComponent;
    [self start];
}
@end

// Dylib được nạp vào app chủ: chờ app active rồi gắn menu vào cửa sổ chính.
// Dùng notification nên chạy được cả khi app đã gọi makeKeyAndVisible hoặc dùng UIScene.
static UIWindow *FindWindow(void) {
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if (![sc isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) if (w.isKeyWindow) return w;
    }
    return nil;
}

__attribute__((constructor)) static void MenuInit(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            UIWindow *w = FindWindow();
            if (w) [[MusicMenu shared] attach:w];
        });
    }];
}
