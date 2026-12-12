#import "BMJsonParser.h"
#import <ctype.h>
#import <stdlib.h>

/*
 * Parser JSON minimalista y puro en C/Objective-C (MRC) compatible con iOS 3.x / 4.2.1
 * (NSJSONSerialization no existe en iOS 4.2.1; aparecio en iOS 5.0).
 */

typedef struct {
    const char *s;
    size_t len;
    size_t pos;
    int depth;
} BMJsonCursor;

static void bm_skip_ws(BMJsonCursor *c) {
    while (c->pos < c->len) {
        unsigned char ch = (unsigned char)c->s[c->pos];
        if (ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n') {
            c->pos++;
        } else {
            break;
        }
    }
}

static id bm_parse_value(BMJsonCursor *c);

static NSString *bm_parse_string(BMJsonCursor *c) {
    if (c->pos >= c->len || c->s[c->pos] != '"') return nil;
    c->pos++;
    NSMutableString *out = [NSMutableString string];
    while (c->pos < c->len) {
        char ch = c->s[c->pos++];
        if (ch == '"') {
            return out;
        }
        if (ch == '\\') {
            if (c->pos >= c->len) return nil;
            char esc = c->s[c->pos++];
            switch (esc) {
                case '"':  [out appendString:@"\""]; break;
                case '\\': [out appendString:@"\\"]; break;
                case '/':  [out appendString:@"/"]; break;
                case 'b':  [out appendString:@"\b"]; break;
                case 'f':  [out appendString:@"\f"]; break;
                case 'n':  [out appendString:@"\n"]; break;
                case 'r':  [out appendString:@"\r"]; break;
                case 't':  [out appendString:@"\t"]; break;
                case 'u': {
                    if (c->pos + 4 > c->len) return nil;
                    char hex[5];
                    memcpy(hex, c->s + c->pos, 4);
                    hex[4] = '\0';
                    c->pos += 4;
                    unichar code = (unichar)strtoul(hex, NULL, 16);
                    [out appendString:[NSString stringWithCharacters:&code length:1]];
                    break;
                }
                default:
                    [out appendFormat:@"%c", esc];
                    break;
            }
        } else {
            /* Leer secuencia UTF-8 normal hasta el siguiente escape o comilla */
            size_t start = c->pos - 1;
            while (c->pos < c->len && c->s[c->pos] != '"' && c->s[c->pos] != '\\') {
                c->pos++;
            }
            NSString *chunk = [[NSString alloc] initWithBytes:(c->s + start)
                                                       length:(c->pos - start)
                                                     encoding:NSUTF8StringEncoding];
            if (chunk) {
                [out appendString:chunk];
                [chunk release];
            }
        }
    }
    return nil;
}

static NSNumber *bm_parse_number(BMJsonCursor *c) {
    size_t start = c->pos;
    BOOL isFloat = NO;
    if (c->pos < c->len && c->s[c->pos] == '-') c->pos++;
    while (c->pos < c->len && isdigit((unsigned char)c->s[c->pos])) c->pos++;
    if (c->pos < c->len && c->s[c->pos] == '.') {
        isFloat = YES;
        c->pos++;
        while (c->pos < c->len && isdigit((unsigned char)c->s[c->pos])) c->pos++;
    }
    if (c->pos < c->len && (c->s[c->pos] == 'e' || c->s[c->pos] == 'E')) {
        isFloat = YES;
        c->pos++;
        if (c->pos < c->len && (c->s[c->pos] == '+' || c->s[c->pos] == '-')) c->pos++;
        while (c->pos < c->len && isdigit((unsigned char)c->s[c->pos])) c->pos++;
    }
    size_t n = c->pos - start;
    if (n == 0 || n >= 64) return nil;
    char buf[64];
    memcpy(buf, c->s + start, n);
    buf[n] = '\0';
    if (isFloat) {
        return [NSNumber numberWithDouble:strtod(buf, NULL)];
    }
    return [NSNumber numberWithLongLong:strtoll(buf, NULL, 10)];
}

static NSArray *bm_parse_array(BMJsonCursor *c) {
    c->pos++; /* skip '[' */
    NSMutableArray *arr = [NSMutableArray array];
    bm_skip_ws(c);
    if (c->pos < c->len && c->s[c->pos] == ']') {
        c->pos++;
        return arr;
    }
    while (c->pos < c->len) {
        bm_skip_ws(c);
        id val = bm_parse_value(c);
        if (!val) return nil;
        [arr addObject:val];
        bm_skip_ws(c);
        if (c->pos < c->len && c->s[c->pos] == ',') {
            c->pos++;
        } else if (c->pos < c->len && c->s[c->pos] == ']') {
            c->pos++;
            return arr;
        } else {
            return nil;
        }
    }
    return nil;
}

static NSDictionary *bm_parse_object(BMJsonCursor *c) {
    c->pos++; /* skip '{' */
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    bm_skip_ws(c);
    if (c->pos < c->len && c->s[c->pos] == '}') {
        c->pos++;
        return dict;
    }
    while (c->pos < c->len) {
        bm_skip_ws(c);
        NSString *key = bm_parse_string(c);
        if (!key) return nil;
        bm_skip_ws(c);
        if (c->pos >= c->len || c->s[c->pos] != ':') return nil;
        c->pos++;
        bm_skip_ws(c);
        id val = bm_parse_value(c);
        if (!val) return nil;
        [dict setObject:val forKey:key];
        bm_skip_ws(c);
        if (c->pos < c->len && c->s[c->pos] == ',') {
            c->pos++;
        } else if (c->pos < c->len && c->s[c->pos] == '}') {
            c->pos++;
            return dict;
        } else {
            return nil;
        }
    }
    return nil;
}

static id bm_parse_value(BMJsonCursor *c) {
    if (c->depth > 32) return nil;
    bm_skip_ws(c);
    if (c->pos >= c->len) return nil;
    char ch = c->s[c->pos];
    c->depth++;
    id result = nil;
    if (ch == '"') {
        result = bm_parse_string(c);
    } else if (ch == '{') {
        result = bm_parse_object(c);
    } else if (ch == '[') {
        result = bm_parse_array(c);
    } else if (ch == 't' && c->pos + 4 <= c->len && strncmp(c->s + c->pos, "true", 4) == 0) {
        c->pos += 4;
        result = [NSNumber numberWithBool:YES];
    } else if (ch == 'f' && c->pos + 5 <= c->len && strncmp(c->s + c->pos, "false", 5) == 0) {
        c->pos += 5;
        result = [NSNumber numberWithBool:NO];
    } else if (ch == 'n' && c->pos + 4 <= c->len && strncmp(c->s + c->pos, "null", 4) == 0) {
        c->pos += 4;
        result = [NSNull null];
    } else if (ch == '-' || isdigit((unsigned char)ch)) {
        result = bm_parse_number(c);
    }
    c->depth--;
    return result;
}

@implementation BMJsonParser

+ (id)parseData:(NSData *)data {
    if (!data || [data length] == 0) return nil;
    BMJsonCursor cursor;
    cursor.s = (const char *)[data bytes];
    cursor.len = [data length];
    cursor.pos = 0;
    cursor.depth = 0;
    return bm_parse_value(&cursor);
}

+ (id)parseString:(NSString *)jsonString {
    if (!jsonString) return nil;
    return [self parseData:[jsonString dataUsingEncoding:NSUTF8StringEncoding]];
}

@end
