// The host's IPv6 listening socket (see backend/OnlineListener.hx). hxcpp makes IPv6 sockets, but its accept() hands Windows room for
// an IPv4 address only, and Windows refuses that for an IPv6 connection: these two are made here, and put inside sockets made by
// Haxe (sys.net.Socket), so everything else (select, reading, writing, closing) is hxcpp's own.
#ifdef HX_WINDOWS
#include <winsock2.h>
#include <ws2tcpip.h>
#pragma comment(lib, "ws2_32.lib")
#else
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <unistd.h>
#include <string.h>
typedef int SOCKET;
#define INVALID_SOCKET (-1)
#define closesocket close
#endif

namespace vortex_net
{
	// The same as hxcpp's (src/hx/libs/std/Socket.cpp; its SSL.cpp keeps a copy too): what a sys.net.Socket's "__s" points to
	struct Wrapper : public hx::Object
	{
		HX_IS_INSTANCE_OF enum { _hx_ClassId = hx::clsIdSocket };
		SOCKET socket;
	};

	// The socket inside `wrapper` becomes `s` (the one it had, made by Haxe and not used, is closed)
	static void adopt(Dynamic wrapper, SOCKET s)
	{
		Wrapper *w = (Wrapper *)wrapper.mPtr;
		SOCKET old = w->socket;
		w->socket = s;
		if (old != INVALID_SOCKET) closesocket(old);
	}

	// Waits on IPv6 only (the IPv4 one is Haxe's): false if it couldn't (no IPv6 on this PC, the port in use...)
	static bool listen6(Dynamic wrapper, int port, int backlog)
	{
		if (wrapper.mPtr == 0) return false;
		SOCKET s = socket(AF_INET6, SOCK_STREAM, 0);
		if (s == INVALID_SOCKET) return false;
		int on = 1;
		// (Android and Linux take IPv4 too by default, and the IPv4 socket already has the port)
		setsockopt(s, IPPROTO_IPV6, IPV6_V6ONLY, (char *)&on, sizeof(on));
		#ifndef HX_WINDOWS
		setsockopt(s, SOL_SOCKET, SO_REUSEADDR, (char *)&on, sizeof(on)); //(like hxcpp's bind)
		#endif
		struct sockaddr_in6 address;
		memset(&address, 0, sizeof(address));
		address.sin6_family = AF_INET6;
		address.sin6_port = htons((unsigned short)port);
		address.sin6_addr = in6addr_any;
		if (bind(s, (struct sockaddr *)&address, sizeof(address)) != 0 || listen(s, backlog) != 0)
		{
			closesocket(s);
			return false;
		}
		adopt(wrapper, s);
		return true;
	}

	// The connection waiting on `listener` goes in `client` (select() said there is one): false if it was gone
	static bool accept6(Dynamic listener, Dynamic client)
	{
		if (listener.mPtr == 0 || client.mPtr == 0) return false;
		SOCKET from = ((Wrapper *)listener.mPtr)->socket;
		hx::EnterGCFreeZone();
		SOCKET s = accept(from, NULL, NULL);
		hx::ExitGCFreeZone();
		if (s == INVALID_SOCKET) return false;
		adopt(client, s);
		return true;
	}
}
