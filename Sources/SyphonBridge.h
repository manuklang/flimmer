#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN

/// Gibt ein Bild an andere Programme auf diesem Mac weiter. Zeile 0 der Textur ist unten (OpenGL-Art).
@interface SyphonOutput : NSObject
- (nullable instancetype)initWithName:(NSString *)name device:(id<MTLDevice>)device;
@property (readonly) BOOL hasClients;
/// Fläche zum Hineinzeichnen; danach `publish`, sobald die GPU fertig ist
- (nullable id<MTLTexture>)surfaceWithWidth:(NSUInteger)width height:(NSUInteger)height NS_SWIFT_NAME(surface(width:height:));
- (void)publish;
- (void)stop;
@end

/// Empfängt das Bild eines anderen Programms. Zeile 0 der Textur ist unten.
@interface SyphonInput : NSObject
/// Laufende Quellen mit den Schlüsseln „app“ und „name“
@property (class, readonly) NSArray<NSDictionary<NSString *, NSString *> *> *servers;
- (nullable instancetype)initWithApp:(NSString *)app name:(NSString *)name device:(id<MTLDevice>)device;
- (nullable instancetype)initWithOutput:(SyphonOutput *)output device:(id<MTLDevice>)device;
@property (readonly) BOOL isValid;
- (nullable id<MTLTexture>)currentFrame;
- (void)stop;
@end

NS_ASSUME_NONNULL_END
