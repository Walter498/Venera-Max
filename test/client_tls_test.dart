import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:venera/network/client_tls.dart';
import 'package:venera/network/app_dio_io.dart';

void main() {
  late Directory temporary;
  late HttpServer server;
  late ClientTlsRegistry registry;
  late Map<String, Object> registration;
  var requests = 0;
  final headersSeen = <HttpHeaders>[];
  Future<void> openssl(List<String> args) async {
    final result = await Process.run('openssl', args, workingDirectory: temporary.path);
    expect(result.exitCode, 0, reason: 'OpenSSL fixture setup failed');
  }
  List<int> read(String file) => File('${temporary.path}/$file').readAsBytesSync();
  setUpAll(() async {
    temporary = Directory.systemTemp.createTempSync('client-tls-test-');
    await openssl(['req','-x509','-newkey','rsa:2048','-nodes','-keyout','ca.key','-out','ca.pem','-days','2','-subj','/CN=Test CA']);
    for (final role in ['server', 'client']) {
      await openssl(['req','-newkey','rsa:2048','-nodes','-keyout','$role.key','-out','$role.csr','-subj','/CN=${role == 'server' ? 'localhost' : 'Client'}']);
      File('${temporary.path}/$role.ext').writeAsStringSync(role == 'server'
        ? 'subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\n'
        : 'extendedKeyUsage=clientAuth\n');
      await openssl(['x509','-req','-in','$role.csr','-CA','ca.pem','-CAkey','ca.key','-CAcreateserial','-out','$role.pem','-days','2','-extfile','$role.ext']);
    }
    await openssl(['pkcs12','-export','-inkey','client.key','-in','client.pem',
      '-out','client.p12','-passout','pass:', '-keypbe','PBE-SHA1-3DES',
      '-certpbe','PBE-SHA1-3DES','-macalg','sha1']);
    final context = SecurityContext(withTrustedRoots: false)
      ..useCertificateChainBytes(read('server.pem'))
      ..usePrivateKeyBytes(read('server.key'))
      ..setTrustedCertificatesBytes(read('ca.pem'));
    server = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, context,
      requestClientCertificate: true);
    server.listen((request) async {
      requests++;
      headersSeen.add(request.headers);
      if (request.certificate == null) {
        request.response.statusCode = 403;
      } else if (request.uri.path == '/redirect') {
        request.response.statusCode = 302;
        request.response.headers.set('location', 'https://example.invalid/');
      } else {
        request.response.headers.set('content-type', 'application/octet-stream');
        request.response.add(List<int>.generate(2048, (i) => i % 251));
      }
      await request.response.close();
    }, onError: (_) {});
    registry = ClientTlsRegistry(allowedHosts: {'test': {'localhost'}},
      allowedPorts: {server.port}, contextFactory: () => SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificatesBytes(read('ca.pem')));
    registration = {'sourceKey':'test','hosts':['localhost'],
      'certificateChain':utf8.decode(read('client.pem')),
      'privateKey':utf8.decode(read('client.key')),'password':'',
      'pkcs12':base64Encode(read('client.p12'))};
  });
  tearDownAll(() async {
    registry.clear();
    await server.close(force: true);
    temporary.deleteSync(recursive: true);
  });
  RequestOptions options([String path = '/ok']) => RequestOptions(
    path: 'https://localhost:${server.port}$path', headers: {clientTlsHeader:'test'},
    connectTimeout: const Duration(seconds: 5), receiveTimeout: const Duration(seconds: 5));
  test('register and stream reuse preserve identity and strip selector', () async {
    expect(registry.handleMessage({'action':'register',...registration}), {'ok':true});
    for (var i=0;i<2;i++) {
      final request = options();
      final response = await registry.fetch(request, null, null, proxy: null);
      final bytes = await response.stream.fold<List<int>>([], (a,b)=>a..addAll(b));
      expect(response.statusCode, 200);
      expect(bytes.length, 2048);
      expect(request.headers.containsKey(clientTlsHeader), isFalse);
    }
    expect(headersSeen.every((h)=>h.value(clientTlsHeader)==null), isTrue);
  });
  test('identity never follows redirects', () async {
    final before = requests;
    final response = await registry.fetch(options('/redirect'),null,null,proxy:null);
    await response.stream.drain<void>();
    expect(response.statusCode,302);
    expect(requests,before+1);
  });
  test('bad host, HTTP, userinfo and port are rejected before network', () async {
    final before = requests;
    for(final url in ['http://localhost:${server.port}/',
      'https://example.invalid/','https://localhost:1/',
      'https://u:p@localhost:${server.port}/']) {
      final r=RequestOptions(path:url,headers:{'X-Venera-Client-TLS':'test'});
      await expectLater(registry.fetch(r,null,null,proxy:null),throwsA(isA<DioException>()));
    }
    expect(requests,before);
  });
  test('production permits only four exact HTTPS hosts and 443', () {
    final policy = ClientTlsRegistry();
    expect(policy.allowedPorts,{443});
    expect(policy.allowedHosts['manjiemao'],hasLength(4));
    expect(policy.allowedHosts['manjiemao'],isNot(contains('www.manjiemao.com')));
    final result=policy.handleMessage({'action':'register',...registration,
      'sourceKey':'manjiemao','hosts':['api.manjiemao.com.evil.invalid']});
    expect(result,{'ok':false,'error':'invalid_client_identity'});
  });
  test('malformed material is sanitized and does not replace good identity', () async {
    expect(registry.handleMessage({'action':'register',...registration,'privateKey':'PRIVATE-DO-NOT-LOG','pkcs12':'INVALID-CONTAINER'}),
      {'ok':false,'error':'invalid_client_identity'});
    final response=await registry.fetch(options(),null,null,proxy:null);
    expect(response.statusCode,200);await response.stream.drain<void>();
  });
  test('registration never disables system trust or swaps in a test CA', () async {
    // Loading a valid client identity must succeed under default system roots.
    // Those roots still must reject our private test server's CA on connect.
    final untrusted = ClientTlsRegistry(allowedHosts:{'test':{'localhost'}},allowedPorts:{server.port});
    expect(untrusted.handleMessage({'action':'register',...registration}), {'ok':true});
    expect(untrusted.handleMessage({'action':'status'}), {'protocol':1,'available':true});
    await expectLater(untrusted.fetch(options(),null,null,proxy:null),
      throwsA(anyOf(isA<DioException>(), isA<HandshakeException>())));
    untrusted.clear();
  });
  test('both app adapters route TLS before ordinary client initialization', () async {
    // Unknown identities fail before Rust init, DNS or ordinary HTTP transport.
    for(final adapter in [createRHttpAdapter(enableProxy:false),createIOAdapter(enableProxy:false)]) {
      await expectLater(adapter.fetch(RequestOptions(path:'https://api.manjiemao.com/',
        headers:{clientTlsHeader:'missing'}),null,null),throwsA(isA<DioException>()));
      adapter.close();
    }
  });
}
