#import "SyphonBridge.h"
#import <IOSurface/IOSurface.h>
#import <Syphon/SyphonServerBase.h>
#import <Syphon/SyphonSubclassing.h>
#import <Syphon/SyphonMetalClient.h>
#import <Syphon/SyphonServerDirectory.h>

@implementation SyphonOutput {
    SyphonServerBase *_server;
    id<MTLDevice> _device;
    id<MTLTexture> _surface;
}

- (nullable instancetype)initWithName:(NSString *)name device:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _server = [[SyphonServerBase alloc] initWithName:name options:nil];
    return _server ? self : nil;
}

- (BOOL)hasClients { return _server.hasClients; }

- (nullable id<MTLTexture>)surfaceWithWidth:(NSUInteger)width height:(NSUInteger)height {
    @synchronized (self) {
        if (_surface.width != width || _surface.height != height) {
            _surface = nil;
            IOSurfaceRef s = [_server newSurfaceForWidth:width height:height options:nil];
            if (s) {
                MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:width height:height mipmapped:NO];
                d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
                _surface = [_device newTextureWithDescriptor:d iosurface:s plane:0];
                CFRelease(s);
            }
        }
        return _surface;
    }
}

- (void)publish { [_server publish]; }
- (void)stop { @synchronized (self) { _surface = nil; } [_server stop]; }
- (NSDictionary *)serverDescription { return _server.serverDescription; }
@end

@implementation SyphonInput {
    SyphonMetalClient *_client;
}

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)servers {
    NSMutableArray *all = [NSMutableArray array];
    for (NSDictionary *d in [SyphonServerDirectory sharedDirectory].servers) {
        id app = d[SyphonServerDescriptionAppNameKey], name = d[SyphonServerDescriptionNameKey];
        [all addObject:@{ @"app": [app isKindOfClass:NSString.class] ? app : @"", @"name": [name isKindOfClass:NSString.class] ? name : @"" }];
    }
    return all;
}

- (nullable instancetype)initWithDescription:(nullable NSDictionary *)description device:(id<MTLDevice>)device {
    if (!description || !(self = [super init])) return nil;
    _client = [[SyphonMetalClient alloc] initWithServerDescription:description device:device options:nil newFrameHandler:^(SyphonMetalClient *c) {}];
    return _client ? self : nil;
}

- (nullable instancetype)initWithApp:(NSString *)app name:(NSString *)name device:(id<MTLDevice>)device {
    return [self initWithDescription:[[SyphonServerDirectory sharedDirectory] serversMatchingName:name appName:app].firstObject device:device];
}

- (nullable instancetype)initWithOutput:(SyphonOutput *)output device:(id<MTLDevice>)device {
    return [self initWithDescription:[output serverDescription] device:device];
}

- (BOOL)isValid { return _client.isValid; }
- (nullable id<MTLTexture>)currentFrame { return [_client newFrameImage]; }
- (void)stop { [_client stop]; }
@end
