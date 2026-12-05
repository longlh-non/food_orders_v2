import 'dart:io';
import 'dart:typed_data';

import 'package:shelf/shelf.dart';

/// The environment variable holding the trusted proxies (decision PS-12).
const trustedProxiesVariable = 'TRUSTED_PROXIES';

/// Used when `TRUSTED_PROXIES` is unset, empty or invalid: Caddy and nginx
/// on the same machine.
const defaultTrustedProxies = '127.0.0.1,::1';

/// Printed at startup when `TRUSTED_PROXIES` has an invalid entry. Names the
/// variable only, never its value.
const invalidTrustedProxiesLine =
    'TRUSTED_PROXIES is invalid, using the default';

/// Printed once per process the first time an untrusted peer sends
/// `X-Forwarded-For`. No address and no header value.
const untrustedForwardedForLine =
    'X-Forwarded-For from an untrusted peer ignored; check TRUSTED_PROXIES';

/// The bucket key of a request whose peer address is unknown (a request that
/// did not come through `shelf_io`, as in most tests). One shared bucket.
const unknownClientKey = 'unknown';

/// The `shelf_io` request context key holding the [HttpConnectionInfo].
const _connectionInfoKey = 'shelf.io.connection_info';

/// The proxies whose `X-Forwarded-For` is believed (`TRUSTED_PROXIES`,
/// decision PS-12): a comma-separated list of IP addresses, read once at
/// startup. Unset or empty = [defaultTrustedProxies]; one invalid entry
/// makes the whole value fall back to the default ([invalid] is then true).
class TrustedProxies {
  TrustedProxies._(this._keys, {required this.invalid});

  /// Parses [raw] (the variable's value; null = unset).
  factory TrustedProxies.parse(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return TrustedProxies._(_defaults(), invalid: false);
    final keys = <String>{};
    for (final part in value.split(',')) {
      final address = InternetAddress.tryParse(part.trim());
      if (address == null) {
        return TrustedProxies._(_defaults(), invalid: true);
      }
      keys.add(_exactKey(address));
    }
    return TrustedProxies._(keys, invalid: false);
  }

  static Set<String> _defaults() => {
    for (final part in defaultTrustedProxies.split(','))
      _exactKey(InternetAddress(part)),
  };

  final Set<String> _keys;

  /// The configured value had an invalid entry; the default is used.
  final bool invalid;

  /// How many different addresses are trusted.
  int get count => _keys.length;

  /// Whether [address] is one of the trusted proxies (an IPv4-mapped IPv6
  /// address counts as its IPv4 address).
  bool contains(InternetAddress address) => _keys.contains(_exactKey(address));

  /// The startup lines: the invalid-value line when it applies, then
  /// `trusted proxies: <count>`. Never a value.
  List<String> describe() => [
    if (invalid) invalidTrustedProxiesLine,
    'trusted proxies: $count',
  ];
}

/// Works out the client address of a request (decisions PS-12, PS-14): the
/// TCP peer; only when the peer is a trusted proxy, the **rightmost**
/// `X-Forwarded-For` entry (the one our own proxy added). A missing or
/// unparsable entry from a trusted peer falls back to the peer. An untrusted
/// peer's `X-Forwarded-For` is ignored, and the first time that happens
/// [untrustedForwardedForLine] is written to [log] once.
///
/// Nothing about an address is ever logged, stored in the database or sent
/// back; the bucket key lives only in memory.
class ClientAddressResolver {
  ClientAddressResolver(this.trusted, {void Function(String line)? log})
    : _log = log ?? ((line) => stderr.writeln(line));

  final TrustedProxies trusted;
  final void Function(String line) _log;
  bool _warned = false;

  /// The TCP peer of [req], or null when it is unknown (no `shelf_io`
  /// connection info, or the connection is already gone).
  static InternetAddress? peerOf(Request req) {
    final info = req.context[_connectionInfoKey];
    if (info is! HttpConnectionInfo) return null;
    try {
      return info.remoteAddress;
    } on Object {
      return null;
    }
  }

  /// The client address of [req], or null when the peer is unknown.
  InternetAddress? addressOf(Request req) {
    final peer = peerOf(req);
    final forwarded = req.headersAll['x-forwarded-for'];
    if (peer == null || !trusted.contains(peer)) {
      if (forwarded != null && !_warned) {
        _warned = true;
        _log(untrustedForwardedForLine);
      }
      return peer;
    }
    if (forwarded == null) return peer;
    final entries = forwarded.join(',').split(',');
    return InternetAddress.tryParse(entries.last.trim()) ?? peer;
  }

  /// The rate-limit bucket key of [req] (see [clientBucketKey]);
  /// [unknownClientKey] when the peer is unknown.
  String bucketKeyOf(Request req) {
    final address = addressOf(req);
    return address == null ? unknownClientKey : clientBucketKey(address);
  }
}

/// The bucket key of [address] (decision PS-14): an IPv4 address (also when
/// written IPv4-mapped, `::ffff:a.b.c.d`) is its own bucket; an IPv6 address
/// counts per `/56` (its first 7 bytes), so one customer's 256 `/64`s share
/// one bucket. Kept in memory only.
String clientBucketKey(InternetAddress address) {
  final raw = _normalized(address);
  if (raw.length == 4) return 'v4:${raw.join('.')}';
  final prefix = [
    for (final byte in raw.sublist(0, 7))
      byte.toRadixString(16).padLeft(2, '0'),
  ].join();
  return 'v6:$prefix/56';
}

/// The whole address as a comparable key (for [TrustedProxies]).
String _exactKey(InternetAddress address) => _normalized(address).join('.');

/// The raw bytes, with an IPv4-mapped IPv6 address turned into its 4 IPv4
/// bytes (a dual-stack socket reports IPv4 peers that way).
Uint8List _normalized(InternetAddress address) {
  final raw = address.rawAddress;
  if (raw.length == 16 &&
      raw.sublist(0, 10).every((b) => b == 0) &&
      raw[10] == 0xff &&
      raw[11] == 0xff) {
    return Uint8List.fromList(raw.sublist(12));
  }
  return raw;
}
