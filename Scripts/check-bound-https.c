/* Local socket and buffer checks only: no connection or internet access. */
#include "BoundHTTPS.h"
#include <assert.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
    unsigned int index = if_nametoindex("lo0");
    assert(index != 0);
    int families[] = {AF_INET, AF_INET6};
    for (size_t i = 0; i < 2; i++) {
        int descriptor = socket(families[i], SOCK_STREAM, 0);
        assert(descriptor >= 0);
        struct ac_https_context context = {index, "lo0", NULL, 0, 0};
        assert(ac_bind_socket(&context, descriptor, CURLSOCKTYPE_IPCXN) == CURL_SOCKOPT_OK);
        unsigned int actual = 0;
        socklen_t length = sizeof(actual);
        assert(getsockopt(descriptor, families[i] == AF_INET ? IPPROTO_IP : IPPROTO_IPV6,
                          families[i] == AF_INET ? IP_BOUND_IF : IPV6_BOUND_IF, &actual, &length) == 0);
        assert(actual == index);
        context.index = 0;
        assert(ac_bind_socket(&context, descriptor, CURLSOCKTYPE_IPCXN) == CURL_SOCKOPT_ERROR);
        context.index = index;
        context.name = "anti-claude-missing-interface";
        assert(ac_bind_socket(&context, descriptor, CURLSOCKTYPE_IPCXN) == CURL_SOCKOPT_ERROR);
        close(descriptor);
    }
    unsigned char bytes[4] = {0};
    struct ac_https_context buffer = {0, "", bytes, sizeof(bytes), 0};
    char input[] = "abcde";
    assert(ac_receive_https(input, 1, 5, &buffer) == 0 && buffer.used == 0);
    assert(ac_receive_https(input, 1, 3, &buffer) == 3 && buffer.used == 3);
    assert(ac_receive_https(input, 1, 2, &buffer) == 0 && buffer.used == 3);
    assert(ac_receive_https(input, SIZE_MAX, 2, &buffer) == 0);
    puts("Bound HTTPS: IPv4/IPv6 interface locks, missing-interface rejection, and buffer limits passed.");
    return 0;
}
