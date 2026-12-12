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
#include <arpa/inet.h>
#include <unistd.h>
#include <string.h>
typedef int SOCKET;
#define INVALID_SOCKET (-1)
#define closesocket close
#endif

namespace vortex_net
{
#ifdef HX_WINDOWS
	// Avoid hxcpp 4.3.2's Array::fromData for the 16 bytes of an IPv6 literal.
	static bool parse6(String text, Array<unsigned char> bytes)
	{
		if (!bytes.mPtr || bytes->length != 16) return false;
		in6_addr address;
		if (InetPtonA(AF_INET6, text.utf8_str(), &address) != 1) return false;
		memcpy(bytes->GetBase(), &address, sizeof(address));
		return true;
	}
#endif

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

	// This PC's IPv6 address on the internet (the one it would send from), or "" with none. A UDP socket "connected" to an address
	// on the internet sends nothing: it only makes the system pick the address it would use. Only global ones count (2000::/3),
	// and not Teredo (2001:0::/32) or 6to4 (2002::/16), which are IPv4 in disguise
	static ::String publicIPv6()
	{
		SOCKET s = socket(AF_INET6, SOCK_DGRAM, 0);
		if (s == INVALID_SOCKET) return HX_CSTRING("");
		struct sockaddr_in6 target;
		memset(&target, 0, sizeof(target));
		target.sin6_family = AF_INET6;
		target.sin6_port = htons(53);
		static const unsigned char dns[16] = {0x20, 0x01, 0x48, 0x60, 0x48, 0x60, 0, 0, 0, 0, 0, 0, 0, 0, 0x88, 0x88}; //(2001:4860:4860::8888)
		memcpy(&target.sin6_addr, dns, 16);
		::String result = HX_CSTRING("");
		if (connect(s, (struct sockaddr *)&target, sizeof(target)) == 0)
		{
			struct sockaddr_in6 mine;
			memset(&mine, 0, sizeof(mine));
			#ifdef HX_WINDOWS
			int length = sizeof(mine);
			#else
			socklen_t length = sizeof(mine);
			#endif
			if (getsockname(s, (struct sockaddr *)&mine, &length) == 0)
			{
				const unsigned char *b = (const unsigned char *)&mine.sin6_addr;
				bool global = (b[0] & 0xE0) == 0x20;
				bool teredo = b[0] == 0x20 && b[1] == 0x01 && b[2] == 0 && b[3] == 0;
				bool sixToFour = b[0] == 0x20 && b[1] == 0x02;
				char text[64];
				if (global && !teredo && !sixToFour && inet_ntop(AF_INET6, &mine.sin6_addr, text, sizeof(text)) != NULL)
					result = ::String::create(text);
			}
		}
		closesocket(s);
		return result;
	}
}
