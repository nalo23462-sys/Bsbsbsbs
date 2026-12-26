// language: Objective-C/Logos, file: Tweak.xm, target: Discord iOS 18
#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import "Process.h"

extern "C" void MSHookFunction(void *symbol, void *replace, void **result);

typedef OSStatus (*AudioUnitRenderProc)(AudioUnit, AudioUnitRenderActionFlags *, const AudioTimeStamp *, UInt32, UInt32, AudioBufferList *);
static AudioUnitRenderProc orig_AudioUnitRender = NULL;

static BOOL dt_is_voice_unit(AudioUnit unit) {
    AudioComponent comp = AudioComponentInstanceGetComponent(unit);
    if (!comp) return NO;
    AudioComponentDescription desc;
    if (AudioComponentGetDescription(comp, &desc) != noErr) return NO;
    return desc.componentSubType == kAudioUnitSubType_VoiceProcessingIO ||
           desc.componentSubType == kAudioUnitSubType_RemoteIO;
}

static double dt_unit_sample_rate(AudioUnit unit) {
    AudioStreamBasicDescription asbd;
    UInt32 size = sizeof(asbd);
    if (AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat,
                             kAudioUnitScope_Input, 1, &asbd, &size) == noErr &&
        asbd.mSampleRate > 0)
        return asbd.mSampleRate;
    return 48000.0;
}

static OSStatus hooked_AudioUnitRender(AudioUnit unit, AudioUnitRenderActionFlags *flags,
                                       const AudioTimeStamp *ts, UInt32 bus,
                                       UInt32 frames, AudioBufferList *ioData) {
    OSStatus st = orig_AudioUnitRender(unit, flags, ts, bus, frames, ioData);
    if (st != noErr || !ioData || frames == 0) return st;
    if (bus != 1) return st;
    if (!dt_is_voice_unit(unit)) return st;
    dt_process_abl(ioData, frames, dt_unit_sample_rate(unit));
    return st;
}

%ctor {
    @autoreleasepool {
        dt_init(48000.0);
        dt_reload_settings();
        MSHookFunction((void *)AudioUnitRender, (void *)hooked_AudioUnitRender,
                       (void **)&orig_AudioUnitRender);

        dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0,
                                                          dispatch_get_global_queue(QOS_CLASS_UTILITY, 0));
        dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0),
                                  NSEC_PER_SEC, NSEC_PER_SEC / 4);
        dispatch_source_set_event_handler(timer, ^{ dt_reload_settings(); });
        dispatch_resume(timer);
    }
}
