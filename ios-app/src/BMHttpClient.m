#import "BMHttpClient.h"

#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>

#include "mbedtls/ctr_drbg.h"
#include "mbedtls/entropy.h"
#include "mbedtls/error.h"
#include "mbedtls/ssl.h"

/*
 * Cliente HTTP/1.1 + HTTPS (TLS 1.2 + SNI con mbedTLS 2.28 LTS) para iPod touch 2G (iOS 4.2.1 ARMv6).
 * Permite conectarse directamente a Tailscale Funnel (https://tu-pc.ts.net) o a tu red local (http://192.168.x.x:8765).
 */

static int bm_arc4_entropy_source(void *data, unsigned char *output, size_t len, size_t *olen) {
    (void)data;
    size_t i = 0;
    while (i < len) {
        uint32_t r = arc4random();
        size_t chunk = (len - i < 4) ? (len - i) : 4;
        memcpy(output + i, &r, chunk);
        i += chunk;
    }
    *olen = len;
    return 0;
}

static int bm_bio_send(void *ctx, const unsigned char *buf, size_t len) {
    int fd = *(int *)ctx;
    ssize_t ret = send(fd, buf, len, 0);
    if (ret < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) return MBEDTLS_ERR_SSL_WANT_WRITE;
        return -1;
    }
    return (int)ret;
}

static int bm_bio_recv(void *ctx, unsigned char *buf, size_t len) {
    int fd = *(int *)ctx;
    ssize_t ret = recv(fd, buf, len, 0);
    if (ret < 0) {
        if (errno == EAGAIN || errno == EWOULDBLOCK) return MBEDTLS_ERR_SSL_WANT_READ;
        return -1;
    }
    return (int)ret;
}

typedef struct {
    int fd;
    BOOL useTls;
    mbedtls_ssl_context ssl;
    mbedtls_ssl_config conf;
    mbedtls_ctr_drbg_context ctr_drbg;
    mbedtls_entropy_context entropy;
} BMConnection;

static int bm_conn_connect(BMConnection *conn, const char *host, const char *port, BOOL useTls, NSString **outError) {
    memset(conn, 0, sizeof(BMConnection));
    conn->fd = -1;
    conn->useTls = useTls;

    struct addrinfo hints, *res = NULL, *p = NULL;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;

    int gai = getaddrinfo(host, port, &hints, &res);
    if (gai != 0 || !res) {
        if (outError) *outError = [NSString stringWithFormat:@"DNS no resuelto (%s): %s", host, gai_strerror(gai)];
        return -1;
    }

    int fd = -1;
    for (p = res; p != NULL; p = p->ai_next) {
        fd = socket(p->ai_family, p->ai_socktype, p->ai_protocol);
        if (fd < 0) continue;

        struct timeval tv;
        tv.tv_sec = 20;
        tv.tv_usec = 0;
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

        int nosig = 1;
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &nosig, sizeof(nosig));

        if (connect(fd, p->ai_addr, p->ai_addrlen) == 0) {
            break;
        }
        close(fd);
        fd = -1;
    }
    freeaddrinfo(res);

    if (fd < 0) {
        if (outError) *outError = [NSString stringWithFormat:@"No se pudo conectar a %s:%s", host, port];
        return -1;
    }
    conn->fd = fd;

    if (!useTls) {
        return 0;
    }

    mbedtls_ssl_init(&conn->ssl);
    mbedtls_ssl_config_init(&conn->conf);
    mbedtls_ctr_drbg_init(&conn->ctr_drbg);
    mbedtls_entropy_init(&conn->entropy);

    mbedtls_entropy_add_source(&conn->entropy, bm_arc4_entropy_source, NULL, 32, MBEDTLS_ENTROPY_SOURCE_STRONG);

    const char *pers = "boumusic_ipod_2g";
    int ret = mbedtls_ctr_drbg_seed(&conn->ctr_drbg, mbedtls_entropy_func, &conn->entropy,
                                    (const unsigned char *)pers, strlen(pers));
    if (ret != 0) {
        if (outError) *outError = [NSString stringWithFormat:@"Error entropia TLS (%d)", ret];
        return -1;
    }

    ret = mbedtls_ssl_config_defaults(&conn->conf, MBEDTLS_SSL_IS_CLIENT,
                                      MBEDTLS_SSL_TRANSPORT_STREAM, MBEDTLS_SSL_PRESET_DEFAULT);
    if (ret != 0) {
        if (outError) *outError = [NSString stringWithFormat:@"Error config TLS (%d)", ret];
        return -1;
    }

    /* Permitir certificados modernos de Let's Encrypt / Tailscale Funnel sin depender de almacenes CA caducados de 2010 */
    mbedtls_ssl_conf_authmode(&conn->conf, MBEDTLS_SSL_VERIFY_NONE);
    mbedtls_ssl_conf_rng(&conn->conf, mbedtls_ctr_drbg_random, &conn->ctr_drbg);
    mbedtls_ssl_conf_min_version(&conn->conf, MBEDTLS_SSL_MAJOR_VERSION_3, MBEDTLS_SSL_MINOR_VERSION_3); /* TLS 1.2 */

    ret = mbedtls_ssl_setup(&conn->ssl, &conn->conf);
    if (ret != 0) {
        if (outError) *outError = [NSString stringWithFormat:@"Error setup TLS (%d)", ret];
        return -1;
    }

    /* SNI es obligatorio para Tailscale Funnel (*.ts.net) */
    mbedtls_ssl_set_hostname(&conn->ssl, host);
    mbedtls_ssl_set_bio(&conn->ssl, &conn->fd, bm_bio_send, bm_bio_recv, NULL);

    while ((ret = mbedtls_ssl_handshake(&conn->ssl)) != 0) {
        if (ret != MBEDTLS_ERR_SSL_WANT_READ && ret != MBEDTLS_ERR_SSL_WANT_WRITE) {
            char errbuf[128];
            mbedtls_strerror(ret, errbuf, sizeof(errbuf));
            if (outError) *outError = [NSString stringWithFormat:@"Error TLS 1.2 handshake: %s", errbuf];
            return -1;
        }
    }
    return 0;
}

static int bm_conn_write_all(BMConnection *conn, const unsigned char *buf, size_t len) {
    size_t sent = 0;
    while (sent < len) {
        int ret;
        if (conn->useTls) {
            ret = mbedtls_ssl_write(&conn->ssl, buf + sent, len - sent);
            if (ret == MBEDTLS_ERR_SSL_WANT_READ || ret == MBEDTLS_ERR_SSL_WANT_WRITE) continue;
        } else {
            ret = (int)send(conn->fd, buf + sent, len - sent, 0);
        }
        if (ret <= 0) return -1;
        sent += (size_t)ret;
    }
    return 0;
}

static int bm_conn_read(BMConnection *conn, unsigned char *buf, size_t len) {
    for (;;) {
        int ret;
        if (conn->useTls) {
            ret = mbedtls_ssl_read(&conn->ssl, buf, len);
            if (ret == MBEDTLS_ERR_SSL_WANT_READ || ret == MBEDTLS_ERR_SSL_WANT_WRITE) continue;
            if (ret == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY) return 0;
        } else {
            ret = (int)recv(conn->fd, buf, len, 0);
        }
        return ret;
    }
}

static void bm_conn_close(BMConnection *conn) {
    if (conn->useTls) {
        mbedtls_ssl_close_notify(&conn->ssl);
        mbedtls_ssl_free(&conn->ssl);
        mbedtls_ssl_config_free(&conn->conf);
        mbedtls_ctr_drbg_free(&conn->ctr_drbg);
        mbedtls_entropy_free(&conn->entropy);
    }
    if (conn->fd >= 0) {
        close(conn->fd);
        conn->fd = -1;
    }
}

static BOOL bm_parse_base_url(NSString *rawUrl, BOOL *outTls, NSString **outHost, NSString **outPort, NSString **outBasePath) {
    if (!rawUrl) return NO;
    NSString *trimmed = [rawUrl stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed length] == 0) return NO;

    BOOL isTls = YES;
    NSString *rest = trimmed;
    if ([trimmed hasPrefix:@"https://"]) {
        isTls = YES;
        rest = [trimmed substringFromIndex:8];
    } else if ([trimmed hasPrefix:@"http://"]) {
        isTls = NO;
        rest = [trimmed substringFromIndex:7];
    }

    NSRange slash = [rest rangeOfString:@"/"];
    NSString *hostPort = (slash.location == NSNotFound) ? rest : [rest substringToIndex:slash.location];
    NSString *basePath = (slash.location == NSNotFound) ? @"" : [rest substringFromIndex:slash.location];
    while ([basePath hasSuffix:@"/"]) {
        basePath = [basePath substringToIndex:[basePath length] - 1];
    }

    NSRange colon = [hostPort rangeOfString:@":"];
    NSString *host = (colon.location == NSNotFound) ? hostPort : [hostPort substringToIndex:colon.location];
    NSString *port = (colon.location == NSNotFound)
        ? (isTls ? @"443" : @"80")
        : [hostPort substringFromIndex:colon.location + 1];

    if ([host length] == 0) return NO;
    *outTls = isTls;
    *outHost = host;
    *outPort = port;
    *outBasePath = basePath;
    return YES;
}

static BOOL bm_decode_chunked_stream(BMConnection *conn,
                                     NSMutableData *initialTail,
                                     NSMutableData *outMemory,
                                     FILE *outFile,
                                     long long *totalWritten,
                                     id<BMDownloadProgressDelegate> delegate) {
    NSMutableData *buf = [[NSMutableData alloc] initWithData:initialTail];
    unsigned char tmp[8192];

    for (;;) {
        /* Buscar \r\n de tamaño del chunk */
        NSRange crlf;
        for (;;) {
            const char *bytes = (const char *)[buf bytes];
            NSUInteger len = [buf length];
            char *found = NULL;
            if (len >= 2) {
                for (NSUInteger i = 0; i + 1 < len; i++) {
                    if (bytes[i] == '\r' && bytes[i + 1] == '\n') {
                        found = (char *)(bytes + i);
                        break;
                    }
                }
            }
            if (found) {
                crlf = NSMakeRange((NSUInteger)(found - bytes), 2);
                break;
            }
            int r = bm_conn_read(conn, tmp, sizeof(tmp));
            if (r <= 0) {
                [buf release];
                return NO;
            }
            [buf appendBytes:tmp length:(NSUInteger)r];
        }

        char sizeStr[32];
        NSUInteger copyLen = crlf.location < 31 ? crlf.location : 31;
        memcpy(sizeStr, [buf bytes], copyLen);
        sizeStr[copyLen] = '\0';
        long chunkSize = strtol(sizeStr, NULL, 16);

        [buf replaceBytesInRange:NSMakeRange(0, crlf.location + 2) withBytes:NULL length:0];

        if (chunkSize <= 0) {
            [buf release];
            return YES;
        }

        /* Leer chunkSize + 2 (\r\n final del chunk) */
        while ((long)[buf length] < chunkSize + 2) {
            int r = bm_conn_read(conn, tmp, sizeof(tmp));
            if (r <= 0) {
                [buf release];
                return NO;
            }
            [buf appendBytes:tmp length:(NSUInteger)r];
        }

        if (outFile) {
            fwrite([buf bytes], 1, (size_t)chunkSize, outFile);
        } else if (outMemory) {
            [outMemory appendBytes:[buf bytes] length:(NSUInteger)chunkSize];
        }
        *totalWritten += chunkSize;
        if (delegate) {
            [delegate downloadProgressBytes:*totalWritten totalBytes:-1];
        }

        [buf replaceBytesInRange:NSMakeRange(0, (NSUInteger)chunkSize + 2) withBytes:NULL length:0];
    }
}

@implementation BMHttpClient

+ (NSString *)savedServerUrl {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:@"bm_server_url"];
    return v ? v : @"";
}

+ (void)saveServerUrl:(NSString *)url {
    NSString *clean = url ? [url stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    [[NSUserDefaults standardUserDefaults] setObject:clean forKey:@"bm_server_url"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (NSString *)savedAuthToken {
    NSString *v = [[NSUserDefaults standardUserDefaults] stringForKey:@"bm_auth_token"];
    return v ? v : @"";
}

+ (void)saveAuthToken:(NSString *)token {
    NSString *clean = token ? [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
    [[NSUserDefaults standardUserDefaults] setObject:clean forKey:@"bm_auth_token"];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

+ (NSString *)musicDirectoryPath {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *docs = [paths objectAtIndex:0];
    NSString *musicDir = [docs stringByAppendingPathComponent:@"Music"];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:musicDir]) {
        [fm createDirectoryAtPath:musicDir withIntermediateDirectories:YES attributes:nil error:nil];
    }
    return musicDir;
}

+ (NSString *)urlEncode:(NSString *)str {
    if (!str) return @"";
    CFStringRef encoded = CFURLCreateStringByAddingPercentEscapes(
        kCFAllocatorDefault,
        (CFStringRef)str,
        NULL,
        CFSTR("!*'();:@&=+$,/?%#[] "),
        kCFStringEncodingUTF8
    );
    NSString *result = [NSString stringWithString:(NSString *)encoded];
    CFRelease(encoded);
    return result;
}

+ (BOOL)performRequestPath:(NSString *)apiPath
                 toMemory:(NSMutableData *)outMemory
                 toFileAt:(NSString *)destPath
                 delegate:(id<BMDownloadProgressDelegate>)delegate
               statusCode:(int *)outStatus
                    error:(NSString **)outError {
    BOOL useTls = YES;
    NSString *host = nil;
    NSString *port = nil;
    NSString *basePath = nil;

    if (!bm_parse_base_url([self savedServerUrl], &useTls, &host, &port, &basePath)) {
        if (outError) *outError = @"Configura la URL del servidor en Ajustes (ej: https://tu-pc.ts.net)";
        return NO;
    }

    BMConnection conn;
    if (bm_conn_connect(&conn, [host UTF8String], [port UTF8String], useTls, outError) != 0) {
        bm_conn_close(&conn);
        return NO;
    }

    NSString *fullPath = [basePath stringByAppendingString:apiPath];
    NSString *token = [self savedAuthToken];
    NSString *hostHeader = (([port isEqualToString:@"443"] && useTls) || ([port isEqualToString:@"80"] && !useTls))
        ? host
        : [NSString stringWithFormat:@"%@:%@", host, port];

    NSMutableString *req = [NSMutableString stringWithFormat:
        @"GET %@ HTTP/1.1\r\n"
         "Host: %@\r\n"
         "User-Agent: Boumusic-iPod/1.0\r\n"
         "Accept-Encoding: identity\r\n"
         "Connection: close\r\n",
        fullPath, hostHeader];
    if ([token length] > 0) {
        [req appendFormat:@"X-Boumusic-Token: %@\r\n", token];
    }
    [req appendString:@"\r\n"];

    NSData *reqData = [req dataUsingEncoding:NSUTF8StringEncoding];
    if (bm_conn_write_all(&conn, (const unsigned char *)[reqData bytes], [reqData length]) != 0) {
        if (outError) *outError = @"Error enviando peticion al servidor";
        bm_conn_close(&conn);
        return NO;
    }

    /* Leer cabeceras HTTP hasta \r\n\r\n */
    NSMutableData *headerBuf = [[NSMutableData alloc] init];
    unsigned char tmp[16384];
    NSInteger headerEnd = -1;
    while (headerEnd < 0 && [headerBuf length] < 32768) {
        int r = bm_conn_read(&conn, tmp, sizeof(tmp));
        if (r <= 0) break;
        [headerBuf appendBytes:tmp length:(NSUInteger)r];
        const char *b = (const char *)[headerBuf bytes];
        NSUInteger blen = [headerBuf length];
        for (NSUInteger i = 0; i + 3 < blen; i++) {
            if (b[i] == '\r' && b[i + 1] == '\n' && b[i + 2] == '\r' && b[i + 3] == '\n') {
                headerEnd = (NSInteger)i;
                break;
            }
        }
    }

    if (headerEnd < 0) {
        [headerBuf release];
        bm_conn_close(&conn);
        if (outError) *outError = @"Respuesta HTTP invalida o incompleta";
        return NO;
    }

    NSString *headerStr = [[NSString alloc] initWithBytes:[headerBuf bytes]
                                                   length:(NSUInteger)headerEnd
                                                 encoding:NSISOLatin1StringEncoding];
    NSArray *lines = [headerStr componentsSeparatedByString:@"\r\n"];
    [headerStr release];

    int status = 0;
    if ([lines count] > 0) {
        NSArray *statusParts = [[lines objectAtIndex:0] componentsSeparatedByString:@" "];
        if ([statusParts count] >= 2) {
            status = [[statusParts objectAtIndex:1] intValue];
        }
    }
    if (outStatus) *outStatus = status;

    long long contentLength = -1;
    BOOL isChunked = NO;
    for (NSUInteger i = 1; i < [lines count]; i++) {
        NSString *line = [lines objectAtIndex:i];
        NSRange sep = [line rangeOfString:@":"];
        if (sep.location == NSNotFound) continue;
        NSString *k = [[[line substringToIndex:sep.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString];
        NSString *v = [[line substringFromIndex:sep.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([k isEqualToString:@"content-length"]) {
            contentLength = [v longLongValue];
        } else if ([k isEqualToString:@"transfer-encoding"] && [[v lowercaseString] rangeOfString:@"chunked"].location != NSNotFound) {
            isChunked = YES;
        }
    }

    NSUInteger bodyStart = (NSUInteger)headerEnd + 4;
    NSMutableData *initialTail = [[NSMutableData alloc] init];
    if (bodyStart < [headerBuf length]) {
        [initialTail appendBytes:((const char *)[headerBuf bytes] + bodyStart)
                          length:([headerBuf length] - bodyStart)];
    }
    [headerBuf release];

    if (status != 200) {
        [initialTail release];
        bm_conn_close(&conn);
        if (outError) {
            if (status == 401) {
                *outError = @"Token incorrecto (HTTP 401). Revisa Ajustes.";
            } else {
                *outError = [NSString stringWithFormat:@"El servidor respondio HTTP %d", status];
            }
        }
        return NO;
    }

    FILE *fp = NULL;
    NSString *partPath = nil;
    if (destPath) {
        partPath = [destPath stringByAppendingString:@".part"];
        fp = fopen([partPath UTF8String], "wb");
        if (!fp) {
            [initialTail release];
            bm_conn_close(&conn);
            if (outError) *outError = @"No se pudo crear archivo local en el iPod";
            return NO;
        }
    }

    long long totalWritten = 0;
    BOOL ok = YES;

    if (isChunked) {
        ok = bm_decode_chunked_stream(&conn, initialTail, outMemory, fp, &totalWritten, delegate);
    } else {
        if ([initialTail length] > 0) {
            if (fp) {
                fwrite([initialTail bytes], 1, [initialTail length], fp);
            } else if (outMemory) {
                [outMemory appendData:initialTail];
            }
            totalWritten += (long long)[initialTail length];
            if (delegate) [delegate downloadProgressBytes:totalWritten totalBytes:contentLength];
        }

        long long lastReported = totalWritten;
        while (contentLength < 0 || totalWritten < contentLength) {
            int r = bm_conn_read(&conn, tmp, sizeof(tmp));
            if (r == 0) break;
            if (r < 0) {
                ok = NO;
                break;
            }
            if (fp) {
                fwrite(tmp, 1, (size_t)r, fp);
            } else if (outMemory) {
                [outMemory appendBytes:tmp length:(NSUInteger)r];
            }
            totalWritten += r;
            if (delegate && (totalWritten - lastReported >= 65536 || (contentLength > 0 && totalWritten >= contentLength))) {
                lastReported = totalWritten;
                [delegate downloadProgressBytes:totalWritten totalBytes:contentLength];
            }
        }
        if (contentLength > 0 && totalWritten < contentLength) {
            ok = NO;
        }
    }

    [initialTail release];
    bm_conn_close(&conn);

    if (fp) {
        fclose(fp);
        if (ok && totalWritten > 128) {
            unlink([destPath UTF8String]);
            if (rename([partPath UTF8String], [destPath UTF8String]) != 0) {
                unlink([partPath UTF8String]);
                if (outError) *outError = @"Error al finalizar guardado en disco";
                return NO;
            }
        } else {
            unlink([partPath UTF8String]);
            if (outError) *outError = @"Descarga incompleta o interrumpida";
            return NO;
        }
    }

    return ok;
}

+ (NSData *)getPath:(NSString *)apiPath statusCode:(int *)outStatus error:(NSString **)outError {
    NSMutableData *mem = [NSMutableData data];
    BOOL ok = [self performRequestPath:apiPath
                              toMemory:mem
                              toFileAt:nil
                              delegate:nil
                            statusCode:outStatus
                                 error:outError];
    return ok ? mem : nil;
}

+ (BOOL)downloadApiPath:(NSString *)apiPath
             toFilePath:(NSString *)destPath
               delegate:(id<BMDownloadProgressDelegate>)delegate
                  error:(NSString **)outError {
    int status = 0;
    return [self performRequestPath:apiPath
                           toMemory:nil
                           toFileAt:destPath
                           delegate:delegate
                         statusCode:&status
                              error:outError];
}

@end
