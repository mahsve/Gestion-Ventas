import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Base de datos SQLite local de la aplicación.
///
/// Se puede abrir con una fábrica distinta (por ejemplo `databaseFactoryFfi`
/// en pruebas o escritorio) sin cambiar el resto del código.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const String fileName = 'inventario.db';
  static const int schemaVersion = 3;

  static Future<AppDatabase> open({
    DatabaseFactory? factory,
    String? path,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await dbFactory.getDatabasesPath(), fileName);

    final db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      final batch = db.batch();
      batch.execute('ALTER TABLE products ADD COLUMN barcode TEXT');
      batch.execute('ALTER TABLE products ADD COLUMN image_path TEXT');
      batch.execute(
        'CREATE UNIQUE INDEX idx_products_barcode '
        'ON products (barcode) WHERE barcode IS NOT NULL',
      );
      await batch.commit(noResult: true);
    }

    if (oldVersion < 3) {
      final batch = db.batch();
      batch.execute(
        'ALTER TABLE sales ADD COLUMN subtotal_usd_cents '
        'INTEGER NOT NULL DEFAULT 0',
      );
      batch.execute(
        'ALTER TABLE sales ADD COLUMN discount_usd_cents '
        'INTEGER NOT NULL DEFAULT 0',
      );
      batch.execute('ALTER TABLE sales ADD COLUMN discount_type TEXT');
      batch.execute('ALTER TABLE sales ADD COLUMN discount_value REAL');
      batch.execute(
        'ALTER TABLE sales ADD COLUMN deducts_inventory '
        'INTEGER NOT NULL DEFAULT 1',
      );
      // Las ventas anteriores no tenían descuento: subtotal = total.
      batch.execute('UPDATE sales SET subtotal_usd_cents = total_usd_cents');
      await batch.commit(noResult: true);
    }
  }

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT,
        sku TEXT,
        barcode TEXT,
        image_path TEXT,
        description TEXT,
        price_usd_cents INTEGER NOT NULL CHECK (price_usd_cents >= 0),
        cost_usd_cents INTEGER,
        stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0),
        min_stock INTEGER NOT NULL DEFAULT 0 CHECK (min_stock >= 0),
        active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE stock_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER NOT NULL,
        delta INTEGER NOT NULL,
        type TEXT NOT NULL,
        reason TEXT,
        reference_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (product_id) REFERENCES products (id) ON DELETE CASCADE
      )
    ''');

    batch.execute('''
      CREATE TABLE clients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT,
        address TEXT,
        notes TEXT,
        active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_id INTEGER,
        payment_type TEXT NOT NULL CHECK (payment_type IN ('contado', 'credito')),
        exchange_rate REAL NOT NULL CHECK (exchange_rate > 0),
        subtotal_usd_cents INTEGER NOT NULL CHECK (subtotal_usd_cents >= 0),
        discount_usd_cents INTEGER NOT NULL DEFAULT 0 CHECK (discount_usd_cents >= 0),
        discount_type TEXT CHECK (discount_type IS NULL OR discount_type IN ('porcentaje', 'monto')),
        discount_value REAL,
        deducts_inventory INTEGER NOT NULL DEFAULT 1 CHECK (deducts_inventory IN (0, 1)),
        total_usd_cents INTEGER NOT NULL CHECK (total_usd_cents > 0),
        total_ves_cents INTEGER NOT NULL CHECK (total_ves_cents >= 0),
        note TEXT,
        status TEXT NOT NULL DEFAULT 'activa' CHECK (status IN ('activa', 'anulada')),
        voided_at TEXT,
        void_reason TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (client_id) REFERENCES clients (id)
      )
    ''');

    batch.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        product_id INTEGER,
        product_name TEXT NOT NULL,
        quantity INTEGER NOT NULL CHECK (quantity > 0),
        unit_price_usd_cents INTEGER NOT NULL CHECK (unit_price_usd_cents >= 0),
        subtotal_usd_cents INTEGER NOT NULL CHECK (subtotal_usd_cents >= 0),
        FOREIGN KEY (sale_id) REFERENCES sales (id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products (id)
      )
    ''');

    batch.execute('''
      CREATE TABLE payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        amount_usd_cents INTEGER NOT NULL CHECK (amount_usd_cents > 0),
        amount_ves_cents INTEGER NOT NULL CHECK (amount_ves_cents >= 0),
        exchange_rate REAL NOT NULL CHECK (exchange_rate > 0),
        method TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'abono',
        note TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (sale_id) REFERENCES sales (id) ON DELETE CASCADE
      )
    ''');

    batch.execute(
      'CREATE UNIQUE INDEX idx_products_barcode '
      'ON products (barcode) WHERE barcode IS NOT NULL',
    );
    batch.execute(
      'CREATE INDEX idx_stock_movements_product '
      'ON stock_movements (product_id, created_at)',
    );
    batch.execute('CREATE INDEX idx_sales_client ON sales (client_id)');
    batch.execute('CREATE INDEX idx_sales_created ON sales (created_at)');
    batch.execute('CREATE INDEX idx_sale_items_sale ON sale_items (sale_id)');
    batch.execute('CREATE INDEX idx_payments_sale ON payments (sale_id)');

    await batch.commit(noResult: true);
  }

  Future<void> close() => db.close();
}
