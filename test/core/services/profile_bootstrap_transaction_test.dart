import 'package:cloud_firestore/cloud_firestore.dart';
// Pigeon SDK transport types already present in the locked transitive graph.
// ignore: depend_on_referenced_packages
import 'package:cloud_firestore_platform_interface/cloud_firestore_platform_interface.dart';
// Match the locked SDK's transaction EventChannel codec exactly.
// ignore: depend_on_referenced_packages, implementation_imports
import 'package:cloud_firestore_platform_interface/src/method_channel/utils/firestore_message_codec.dart';
import 'package:collect_story/data/datasources/remote/firestore_user_service.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:firebase_core/firebase_core.dart';
// Existing SDK test bridge; no runtime dependency added.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Decode the native-only values sent by the locked SDK's v7.2.0 codec.
// The real plugin decodes these in platform code; this test substitutes
// only the transport, never the FirestoreUserService or transaction callback.
class _QaNativeCodec extends FirestoreMessageCodec {
  const _QaNativeCodec();

  @override
  Object? readValueOfType(int type, ReadBuffer buffer) {
    switch (type) {
      case 133:
        return PigeonDocumentOption.decode(readValue(buffer)!);
      case 142:
        return PigeonTransactionCommand.decode(readValue(buffer)!);
      case 187:
        return 'synthetic-server-timestamp';
      case 192:
        final size = readSize(buffer);
        return FieldPath(
          List.generate(size, (_) => readValue(buffer)! as String),
        );
      case 196:
        final app = readValue(buffer);
        final database = readValue(buffer);
        readValue(buffer); // consume SDK settings
        return {'app': app, 'database': database};
      case 198:
        return readValue(buffer);
      default:
        return super.readValueOfType(type, buffer);
    }
  }
}

class _User extends Fake implements User {
  @override
  String get uid => 'synthetic-owner';
  @override
  String? get email => 'synthetic@example.invalid';
  @override
  String? get displayName => 'Synthetic';
  @override
  String? get photoURL => null;
}

const _prefix =
    'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi.';
const _path = 'users/synthetic-owner';

PigeonDocumentSnapshot _snapshot(Map<String?, Object?>? data) =>
    PigeonDocumentSnapshot(
      path: _path,
      data: data,
      metadata: PigeonSnapshotMetadata(
        hasPendingWrites: false,
        isFromCache: false,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setupFirebaseCoreMocks();

  test(
      'SDK transaction retry touches an existing profile instead of overwriting it',
      () async {
    final app = await Firebase.initializeApp();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final codec = FirebaseFirestoreHostApi.codec;
    const event = EventChannel(
      'plugins.flutter.io/firebase_firestore/transaction/qa-profile',
      StandardMethodCodec(_QaNativeCodec()),
    );
    late MockStreamHandlerEventSink sink;
    var reads = 0;
    var directSets = 0;
    final commands = <List<PigeonTransactionCommand>>[];
    messenger
      ..setMockDecodedMessageHandler<Object?>(
        BasicMessageChannel<Object?>('${_prefix}documentReferenceGet', codec),
        (_) async => <Object?>[_snapshot(null)],
      )
      ..setMockDecodedMessageHandler<Object?>(
        BasicMessageChannel<Object?>('${_prefix}documentReferenceSet', codec),
        (_) async {
          directSets++;
          return <Object?>[
            'permission-denied',
            'Concurrent profile exists',
            null,
          ];
        },
      )
      ..setMockDecodedMessageHandler<Object?>(
        BasicMessageChannel<Object?>('${_prefix}transactionCreate', codec),
        (_) async => <Object?>['qa-profile'],
      )
      ..setMockStreamHandler(
        event,
        MockStreamHandler.inline(
          onListen: (_, events) {
            sink = events..success({'appName': app.name});
          },
        ),
      )
      ..setMockDecodedMessageHandler<Object?>(
        BasicMessageChannel<Object?>('${_prefix}transactionGet', codec),
        (_) async {
          reads++;
          return <Object?>[
            _snapshot(
              reads == 1
                  ? null
                  : {
                      'id': 'synthetic-owner',
                      'totalXp': 300,
                      'currentLevel': 2,
                    },
            ),
          ];
        },
      )
      ..setMockDecodedMessageHandler<Object?>(
        const BasicMessageChannel<Object?>(
          '${_prefix}transactionStoreResult',
          _QaNativeCodec(),
        ),
        (message) async {
          final args = message! as List<Object?>;
          commands.add(
            (args[2]! as List<Object?>).cast<PigeonTransactionCommand>(),
          );
          // Simulate the native SDK's contention retry after Admin created
          // the profile; the first command is not committed.
          Future<void>.delayed(Duration.zero, () {
            sink.success(
              commands.length == 1 ? {'appName': app.name} : {'complete': true},
            );
          });
          return <Object?>[null];
        },
      );
    final service = FirestoreUserService(firestore: FirebaseFirestore.instance);
    await service.ensureUserDoc(_User());
    expect(directSets, 0);
    expect(reads, 2);
    expect(commands, hasLength(2));
    expect(commands.first.single.type, PigeonTransactionType.set);
    expect(commands.first.single.data!['totalXp'], 0);
    expect(commands.first.single.data!['isPremium'], isFalse);
    expect(commands.last.single.type, PigeonTransactionType.update);
    final updateFields = commands.last.single.data!.keys
        .map(
          (key) => key is FieldPath ? key.components.join('.') : key.toString(),
        )
        .toSet();
    expect(updateFields, {'lastLoginAt', 'email', 'displayName'});
  });

  test('profile patch refuses privileged fields before any SDK write',
      () async {
    await Firebase.initializeApp();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var writes = 0;
    for (final suffix in ['documentReferenceSet', 'documentReferenceUpdate']) {
      messenger.setMockMessageHandler('$_prefix$suffix', (_) async {
        writes++;
        return const StandardMessageCodec().encodeMessage(<Object?>[null]);
      });
    }
    final service = FirestoreUserService(firestore: FirebaseFirestore.instance);
    await expectLater(
      service.updateUserDoc('synthetic-owner', {'totalXp': 9999}),
      throwsA(isA<ArgumentError>()),
    );
    expect(writes, 0);
  });
}
