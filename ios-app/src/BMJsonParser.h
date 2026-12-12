#import <Foundation/Foundation.h>

@interface BMJsonParser : NSObject
+ (id)parseData:(NSData *)data;
+ (id)parseString:(NSString *)jsonString;
@end
