import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

const clientTlsHeader = 'x-venera-client-tls';

/// Script credentials are memory-only and never included in exception text.
/// An identity cannot be attached to arbitrary URLs or redirects.
class ClientTlsRegistry {
  ClientTlsRegistry({
    this.allowedHosts = productionHosts,
    this.allowedPorts = const {443},
    SecurityContext Function()? contextFactory,
  }) : _contextFactory = contextFactory ?? (() => SecurityContext(withTrustedRoots: true));

  static const productionHosts = <String, Set<String>>{
    'manjiemao': {
      'basedata.manjiemao.com', 'api.manjiemao.com',
      'data.manjiemao.com', 'data1.manjiemao.com',
    },
  };
  static final instance = ClientTlsRegistry();
  final Map<String, Set<String>> allowedHosts;
  final Set<int> allowedPorts;
  final SecurityContext Function() _contextFactory;
  final _identities = <String, _ClientIdentity>{};

  Object handleMessage(Map message) {
    try {
      switch (message['action']) {
        case 'status':
          return {'protocol': 1, 'available': true};
        case 'register':
          register(message);
          return {'ok': true};
        case 'clear':
          final key = message['sourceKey'];
          if (key is! String || !allowedHosts.containsKey(key)) {
            return {'ok': false, 'error': 'unsupported_source'};
          }
          _identities.remove(key)?.close();
          return {'ok': true};
        default:
          return {'ok': false, 'error': 'unsupported_action'};
      }
    } catch (_) {
      // Never stringify parsing/TLS errors: they may contain key material.
      return {'ok': false, 'error': 'invalid_client_identity'};
    }
  }

  void register(Map message) {
    final key = message['sourceKey'];
    final hosts = message['hosts'];
    final certificate = message['certificateChain'];
    final privateKey = message['privateKey'];
    final password = message['password'];
    final policy = allowedHosts[key];
    if (key is! String || policy == null || hosts is! List || hosts.isEmpty ||
        hosts.length > policy.length || hosts.any((host) => host is! String || !policy.contains(host)) ||
        certificate is! String || privateKey is! String || password is! String ||
        certificate.isEmpty || privateKey.isEmpty || certificate.length > 131072 ||
        privateKey.length > 131072 || password.length > 4096) {
      throw const FormatException('Invalid TLS registration');
    }
    final context = _contextFactory();
    final pkcs12 = message['pkcs12'];
    if (pkcs12 != null) {
      if (pkcs12 is! String || pkcs12.isEmpty || pkcs12.length > 262144) {
        throw const FormatException('Invalid TLS container');
      }
      // Apple's system-root-backed TLS context requires PKCS#12 containing
      // both the client key and chain. PEM-only works on the custom-root test
      // context but is not a valid substitute for the actual iOS route.
      final container = base64Decode(pkcs12);
      // BoringSSL contexts require an explicit chain as well as the key;
      // Apple's native implementation treats the chain call as a no-op.
      context.useCertificateChainBytes(container, password: password);
      context.usePrivateKeyBytes(container, password: password);
    } else {
      if (Platform.isIOS || Platform.isMacOS) {
        throw const FormatException('Apple TLS requires a PKCS12 identity');
      }
      context.useCertificateChainBytes(utf8.encode(certificate));
      context.usePrivateKeyBytes(utf8.encode(privateKey), password: password);
    }
    final next = _ClientIdentity(context, hosts.cast<String>().toSet());
    // Validate the replacement before retiring the last working identity.
    _identities.remove(key)?.close();
    _identities[key] = next;
  }

  static String? selector(Map<String, dynamic> headers) {
    final values = headers.entries.where((entry) => entry.key.toLowerCase() == clientTlsHeader).toList();
    if (values.isEmpty) return null;
    if (values.length != 1 || values.single.value is! String || (values.single.value as String).isEmpty) {
      throw const FormatException('Invalid TLS selector');
    }
    return values.single.value as String;
  }

  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream,
      Future<void>? cancel, {required String? proxy}) async {
    final key = selector(options.headers);
    options.headers.removeWhere((name, _) => name.toLowerCase() == clientTlsHeader);
    final identity = _identities[key];
    final uri = options.uri;
    if (identity == null || uri.scheme != 'https' || !allowedPorts.contains(uri.port) ||
        uri.userInfo.isNotEmpty || !identity.hosts.contains(uri.host.toLowerCase())) {
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError,
        message: 'Client TLS target or identity not allowed');
    }
    options.followRedirects = false;
    options.maxRedirects = 0;
    // Cache by proxy as well as identity. Never close a client before its
    // response stream has been consumed by the image/reader/download caller.
    final adapter = identity.adapters.putIfAbsent(proxy ?? '', () => IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient(context: identity.context);
        client.findProxy = (_) => proxy == null ? 'DIRECT' : 'PROXY $proxy';
        // Intentionally do NOT inherit ignoreBadCertificate from app settings.
        client.connectionTimeout = options.connectTimeout ?? const Duration(seconds: 15);
        client.idleTimeout = const Duration(seconds: 30);
        return client;
      },
    ));
    return adapter.fetch(options, stream, cancel);
  }

  void clear() {
    for (final identity in _identities.values) { identity.close(); }
    _identities.clear();
  }
}

class _ClientIdentity {
  _ClientIdentity(this.context, this.hosts);
  final SecurityContext context;
  final Set<String> hosts;
  final adapters = <String, IOHttpClientAdapter>{};
  void close() {
    for (final adapter in adapters.values) { adapter.close(force: false); }
    adapters.clear();
  }
}
