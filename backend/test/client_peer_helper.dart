import 'dart:io';

/// The `shelf_io` connection info of a request from [peer] (an IP address
/// as text), for tests that call a handler directly: `{}` for null (no
/// peer known, like any request not made by `shelf_io`).
Map<String, Object> peerContext(String? peer) => peer == null
    ? const {}
    : {'shelf.io.connection_info': FakeConnectionInfo(InternetAddress(peer))};

/// A stand-in for the [HttpConnectionInfo] `shelf_io` puts on a request.
class FakeConnectionInfo implements HttpConnectionInfo {
  FakeConnectionInfo(this.remoteAddress);

  @override
  final InternetAddress remoteAddress;

  @override
  int get remotePort => 40000;

  @override
  int get localPort => 3000;
}
