import 'package:intelliscreen_backend/intelliscreen_backend.dart';
import 'package:postgres/postgres.dart';
import 'package:test/test.dart';

void main() {
  group('PostgresConnectionConfig.fromUrl', () {
    test('parses Neon PostgreSQL connection URL with sslmode=require', () {
      final parsed = PostgresConnectionConfig.fromUrl(
        'postgresql://neondb_owner:secret_pw@ep-cool-leaf-1234.us-east-2.aws.neon.tech/neondb?sslmode=require',
      );
      expect(parsed.endpoint.host, 'ep-cool-leaf-1234.us-east-2.aws.neon.tech');
      expect(parsed.endpoint.port, 5432);
      expect(parsed.endpoint.database, 'neondb');
      expect(parsed.endpoint.username, 'neondb_owner');
      expect(parsed.endpoint.password, 'secret_pw');
      expect(parsed.sslMode, SslMode.require);
    });

    test('supports custom port and sslmode=verify-full', () {
      final parsed = PostgresConnectionConfig.fromUrl(
        'postgres://user:pass@db.example.com:5433/appdb?sslmode=verify-full',
      );
      expect(parsed.endpoint.port, 5433);
      expect(parsed.sslMode, SslMode.verifyFull);
    });

    test('rejects empty or non-postgres URLs', () {
      expect(
        () => PostgresConnectionConfig.fromUrl(''),
        throwsFormatException,
      );
      expect(
        () => PostgresConnectionConfig.fromUrl('sqlite:///local.db'),
        throwsFormatException,
      );
    });
  });

  group('InMemoryDatabaseStore seeding', () {
    test('idempotent initDb seeds 4 demo profiles without duplicates',
        () async {
      final store = InMemoryDatabaseStore();
      await store.initDb();
      await store.initDb();
      final user = await store.createUser(
        email: 'a@b.co',
        passwordHash: 'hash',
        role: 'parent',
      );
      final children = await store.listAccessibleChildren(user.id);
      expect(
        children.map((c) => c.participantCode),
        ['demo-1', 'demo-2', 'demo-3', 'demo-4'],
      );
    });
  });
}
