#include "ProxyAudioDevice.h"
#include <cassert>
#include <cmath>
#include <cstdio>
#include <thread>
#include <chrono>
/// What the driver announces to the audio server; the app sleeps until it hears this.
static int announced=0;
static AudioObjectPropertyAddress lastAnnounced;
static OSStatus hear(AudioServerPlugInHostRef,AudioObjectID,UInt32 n,const AudioObjectPropertyAddress *a) { announced++;if(n) lastAnnounced=a[0];return 0; }
int main() {
    ProxyAudioDevice d;
    Float32 l=-1,r=-1;
    d.calculateVolumeFactors(0.9,0.9,false,l,r); assert(l==0 && r==0);
    d.setConfigurationValue(ProxyAudioDevice::ConfigType::bridgeReady,CFSTR("1"));
    d.calculateVolumeFactors(0.9,0.9,false,l,r); assert(l==1 && r==1);
    d.calculateVolumeFactors(0.9,0.9,true,l,r); assert(l==0 && r==0);
    d.calculateVolumeFactors(0,0,false,l,r); assert(l==0 && r==0);
    d.calculateVolumeFactors(NAN,NAN,false,l,r); assert(l==0 && r==0);
    d.calculateVolumeFactors(0.9,0,false,l,r); assert(l==1 && r==1);
    d.setConfigurationValue(ProxyAudioDevice::ConfigType::bridgeReady,CFSTR("0"));
    d.calculateVolumeFactors(0.9,0.9,false,l,r); assert(l==0 && r==0);
    d.setConfigurationValue(ProxyAudioDevice::ConfigType::bridgeReady,CFSTR("1"));
    std::this_thread::sleep_for(std::chrono::milliseconds(2100));
    d.calculateVolumeFactors(0.9,0.9,false,l,r); assert(l==0 && r==0);
    assert(d.copyDefaultProxyOutputDeviceUID()==nullptr);
    d.setConfigurationValue(ProxyAudioDevice::ConfigType::volumeRange,CFSTR("-60,-20"));
    assert(d.kVolume_MinDB.load()==-60 && d.kVolume_MaxDB.load()==-20);
    d.setConfigurationValue(ProxyAudioDevice::ConfigType::volumeRange,CFSTR("-10,-20"));
    assert(d.kVolume_MinDB.load()==-60 && d.kVolume_MaxDB.load()==-20);
    d.setConfigurationValue(ProxyAudioDevice::ConfigType::volumeRange,CFSTR("nan,0"));
    assert(d.kVolume_MinDB.load()==-60 && d.kVolume_MaxDB.load()==-20);
    // Protocol 4: one prefixed write applies a command; invalid commands are rejected, other names are renames.
    using R=ProxyAudioDevice::CommandResult;
    assert(d.handleConfigurationCommand(CFSTR("Detent/4:volumeRange=-50,-10"),42)==R::applied);
    assert(d.kVolume_MinDB.load()==-50 && d.kVolume_MaxDB.load()==-10);
    assert(d.handleConfigurationCommand(CFSTR("Detent/4:volumeRange=-5,-10"),42)==R::rejected);
    assert(d.kVolume_MinDB.load()==-50 && d.kVolume_MaxDB.load()==-10);
    assert(d.handleConfigurationCommand(CFSTR("Detent/4:unknown=1"),42)==R::rejected);
    assert(d.handleConfigurationCommand(CFSTR("volumeRange=-60,-20"),42)==R::notACommand);
    assert(d.kVolume_MinDB.load()==-50);
    assert(d.handleConfigurationCommand(CFSTR("Detent/4:bridgeReady=1"),42)==R::applied);
    d.calculateVolumeFactors(0.9,0.9,false,l,r); assert(l==1 && r==1);
    {
        AudioServerPlugInHostInterface host={};host.PropertiesChanged=hear;d.gPlugIn_Host=&host;
        auto driver=static_cast<AudioServerPlugInDriverRef>(ProxyAudio_Create(NULL,kAudioServerPlugInTypeUUID));
        auto set=[&](AudioObjectID control,AudioObjectPropertySelector property,UInt32 size,const void *value) {
            AudioObjectPropertyAddress a={property,kAudioObjectPropertyScopeGlobal,0};announced=0;
            assert(d.SetPropertyData(driver,control,42,&a,0,NULL,size,value)==0);return announced; };
        Float32 level=0.41f;UInt32 on=1;
        for (AudioObjectID side : {kObjectID_Volume_Output_L,kObjectID_Volume_Output_R}) {
            level+=0.01f;assert(set(side,kAudioLevelControlPropertyScalarValue,sizeof level,&level)==1);
            assert(lastAnnounced.mSelector==kAudioLevelControlPropertyScalarValue && lastAnnounced.mElement==(side==kObjectID_Volume_Output_L ? 1 : 2));
            assert(set(side,kAudioLevelControlPropertyScalarValue,sizeof level,&level)==0);
        }
        assert(set(kObjectID_Mute_Output_Master,kAudioBooleanControlPropertyValue,sizeof on,&on)==1);
        assert(set(kObjectID_Mute_Output_Master,kAudioBooleanControlPropertyValue,sizeof on,&on)==0);
        d.gPlugIn_Host=NULL;
    }
    puts("PASS: a new level or mute is announced once to the audio server, an unchanged one is not");
    puts("PASS: atomic prefixed configuration commands; invalid commands rejected; plain names stay box renames");
    puts("PASS: configurable dB range and invalid-range rejection; driver defaults silent; unity pass-through with lease; mute/zero/NaN silence; explicit stop; expired lease; no fallback device");
}
