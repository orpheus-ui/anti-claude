#ifndef ANTI_CLAUDE_BOUND_HTTPS_H
#define ANTI_CLAUDE_BOUND_HTTPS_H

#include <curl/curl.h>
#include <net/if.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdint.h>
#include <string.h>
#include <sys/socket.h>

/* System libcurl supplies TLS and HTTP parsing. Every socket must be bound to
 * the exact Darwin interface index; address-only binding is insufficient. */
struct ac_https_context {
    unsigned int index;
    const char *name;
    unsigned char *bytes;
    size_t capacity;
    size_t used;
};

static pthread_once_t ac_curl_once = PTHREAD_ONCE_INIT;
static CURLcode ac_curl_initialized = CURLE_FAILED_INIT;
static void ac_init_curl(void) { ac_curl_initialized = curl_global_init(CURL_GLOBAL_DEFAULT); }

static int ac_bind_socket(void *opaque, curl_socket_t socket, curlsocktype purpose) {
    struct ac_https_context *context = opaque;
    if (purpose != CURLSOCKTYPE_IPCXN || !context->index ||
        if_nametoindex(context->name) != context->index) return CURL_SOCKOPT_ERROR;
    struct sockaddr_storage address;
    socklen_t length = sizeof(address);
    if (getsockname(socket, (struct sockaddr *)&address, &length)) return CURL_SOCKOPT_ERROR;
    int level, option;
    if (address.ss_family == AF_INET) { level = IPPROTO_IP; option = IP_BOUND_IF; }
    else if (address.ss_family == AF_INET6) { level = IPPROTO_IPV6; option = IPV6_BOUND_IF; }
    else return CURL_SOCKOPT_ERROR;
    if (setsockopt(socket, level, option, &context->index, sizeof(context->index))) return CURL_SOCKOPT_ERROR;
    unsigned int actual = 0;
    length = sizeof(actual);
    if (getsockopt(socket, level, option, &actual, &length) || actual != context->index) return CURL_SOCKOPT_ERROR;
    return CURL_SOCKOPT_OK;
}

static size_t ac_receive_https(char *bytes, size_t size, size_t count, void *opaque) {
    struct ac_https_context *context = opaque;
    if (count && size > SIZE_MAX / count) return 0;
    size_t length = size * count;
    if (length > context->capacity - context->used) return 0;
    memcpy(context->bytes + context->used, bytes, length);
    context->used += length;
    return length;
}

static int ac_https_progress(void *opaque, curl_off_t a, curl_off_t b, curl_off_t c, curl_off_t d) {
    (void)a; (void)b; (void)c; (void)d;
    struct ac_https_context *context = opaque;
    return if_nametoindex(context->name) != context->index;
}

/* resolve is either NULL or a fixed hostname:port:literal-IP entry. */
static inline int ac_bound_https_get(const char *url, const char *accept,
                                    const char *name, unsigned int index,
                                    const char *resolve, unsigned char *bytes,
                                    size_t capacity, size_t *used, long *status) {
    pthread_once(&ac_curl_once, ac_init_curl);
    if (ac_curl_initialized != CURLE_OK) return ac_curl_initialized;
    if (!index || if_nametoindex(name) != index) return CURLE_INTERFACE_FAILED;
    CURL *curl = curl_easy_init();
    if (!curl) return CURLE_FAILED_INIT;
    struct ac_https_context context = {index, name, bytes, capacity, 0};
    struct curl_slist *headers = curl_slist_append(NULL, accept);
    struct curl_slist *addresses = resolve ? curl_slist_append(NULL, resolve) : NULL;
    CURLcode result = CURLE_OUT_OF_MEMORY;
    if (!headers || (resolve && !addresses)) goto cleanup;
#define AC_HTTPS_SET(option, value) do { result = curl_easy_setopt(curl, option, value); if (result != CURLE_OK) goto cleanup; } while (0)
    AC_HTTPS_SET(CURLOPT_URL, url);
    AC_HTTPS_SET(CURLOPT_PROTOCOLS_STR, "https");
    AC_HTTPS_SET(CURLOPT_SSL_VERIFYPEER, 1L);
    AC_HTTPS_SET(CURLOPT_SSL_VERIFYHOST, 2L);
    AC_HTTPS_SET(CURLOPT_SSLVERSION, (long)CURL_SSLVERSION_TLSv1_2);
    AC_HTTPS_SET(CURLOPT_HTTP_VERSION, (long)CURL_HTTP_VERSION_1_1);
    AC_HTTPS_SET(CURLOPT_HTTPHEADER, headers);
    AC_HTTPS_SET(CURLOPT_USERAGENT, "AntiClaude-VPN-Check/1");
    AC_HTTPS_SET(CURLOPT_PROXY, "");
    AC_HTTPS_SET(CURLOPT_NOPROXY, "*");
    AC_HTTPS_SET(CURLOPT_NETRC, (long)CURL_NETRC_IGNORED);
    AC_HTTPS_SET(CURLOPT_FOLLOWLOCATION, 0L);
    AC_HTTPS_SET(CURLOPT_NOSIGNAL, 1L);
    AC_HTTPS_SET(CURLOPT_CONNECTTIMEOUT_MS, 5000L);
    AC_HTTPS_SET(CURLOPT_TIMEOUT_MS, 10000L);
    AC_HTTPS_SET(CURLOPT_WRITEFUNCTION, ac_receive_https);
    AC_HTTPS_SET(CURLOPT_WRITEDATA, &context);
    AC_HTTPS_SET(CURLOPT_SOCKOPTFUNCTION, ac_bind_socket);
    AC_HTTPS_SET(CURLOPT_SOCKOPTDATA, &context);
    AC_HTTPS_SET(CURLOPT_NOPROGRESS, 0L);
    AC_HTTPS_SET(CURLOPT_XFERINFOFUNCTION, ac_https_progress);
    AC_HTTPS_SET(CURLOPT_XFERINFODATA, &context);
    if (addresses) AC_HTTPS_SET(CURLOPT_RESOLVE, addresses);
    result = curl_easy_perform(curl);
cleanup:
#undef AC_HTTPS_SET
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, status);
    *used = context.used;
    curl_slist_free_all(headers);
    curl_slist_free_all(addresses);
    curl_easy_cleanup(curl);
    return result;
}
#endif
