#import <Foundation/Foundation.h>

@protocol BMDownloadProgressDelegate <NSObject>
- (void)downloadProgressBytes:(long long)downloaded totalBytes:(long long)total;
@end

@interface BMHttpClient : NSObject

+ (NSString *)savedServerUrl;
+ (void)saveServerUrl:(NSString *)url;
+ (NSString *)savedAuthToken;
+ (void)saveAuthToken:(NSString *)token;

+ (NSString *)musicDirectoryPath;
+ (NSString *)urlEncode:(NSString *)str;

/* Peticion GET que devuelve el cuerpo en memoria (para /api/ping, /api/list, /api/search) */
+ (NSData *)getPath:(NSString *)apiPath
         statusCode:(int *)outStatus
              error:(NSString **)outError;

/* Descarga en streaming directo a disco en bloques de 16 KB (minimo uso de RAM para iPod 2G) */
+ (BOOL)downloadApiPath:(NSString *)apiPath
             toFilePath:(NSString *)destPath
               delegate:(id<BMDownloadProgressDelegate>)delegate
                  error:(NSString **)outError;

@end
