import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'access.dart';
import 'format.dart';
import 'models.dart';

final dataVersion = ValueNotifier<int>(0);

SupabaseClient get _db => Supabase.instance.client;

String? _clean(String text) => text.trim().isEmpty ? null : text.trim();

Future<T> _write<T>(Future<T> Function() action) async {
  final result = await action();
  dataVersion.value++;
  return result;
}

class Api {
  static Future<void> signIn(String login, String password) =>
      _db.auth.signInWithPassword(email: loginToEmail(login), password: password);

  static String get login {
    final email = _db.auth.currentUser?.email ?? '';
    return emailToLogin(email) ?? email;
  }

  static Future<void> signOut() => _db.auth.signOut();

  static String? get userId => _db.auth.currentUser?.id;

  static Future<Access?> access() async {
    final data = await _db.rpc('my_access');
    return data == null ? null : Access.fromJson(data as Json);
  }

  static Future<List<AppUser>> users() async {
    final rows = await _db.rpc('list_users') as List;
    return [for (final r in rows) AppUser.fromJson(r as Json)];
  }

  static Future<Json> _users(Json body) async {
    try {
      final response = await _db.functions.invoke('users', body: body);
      return response.data as Json;
    } on FunctionException catch (e) {
      final details = e.details;
      throw UserServiceError(details is Map ? '${details['error']}' : 'unavailable');
    } catch (_) {
      throw const UserServiceError('unavailable');
    }
  }

  static Future<void> saveUser({
    String? id,
    required String? login,
    required String password,
    required String name,
    required bool admin,
    required bool active,
    required bool costs,
    required Permissions permissions,
  }) => _write(() async {
    var userId = id;
    if (userId == null) {
      final created = await _users({'action': 'create', 'email': loginToEmail(login!), 'password': password});
      userId = created['id'] as String;
    } else if (login != null) {
      await _users({
        'action': 'update',
        'id': userId,
        'email': loginToEmail(login),
        if (password.isNotEmpty) 'password': password,
      });
      if (userId == Api.userId) await _db.auth.refreshSession();
    } else if (password.isNotEmpty) {
      await _users({'action': 'password', 'id': userId, 'password': password});
    }
    await _db.rpc(
      'save_user',
      params: {
        'p_user': userId,
        'p_name': name,
        'p_admin': admin,
        'p_active': active,
        'p_costs': costs,
        'p_permissions': admin ? <String, dynamic>{} : permissionsToJson(permissions),
      },
    );
  });

  static Future<void> deleteUser(String id) => _write(() => _users({'action': 'delete', 'id': id}));

  static Future<List<Lookup>> units() async {
    final rows = await _db.from('units').select().order('id', ascending: true);
    return [for (final r in rows) Lookup.fromJson(r)];
  }

  static Future<List<Reason>> reasons() async {
    final rows = await _db.from('adjustment_reasons').select().order('id', ascending: true);
    return [for (final r in rows) Reason.fromJson(r)];
  }

  static Future<List<MaterialStock>> materials() async {
    final rows = await _db.from('material_stock').select().order('name', ascending: true);
    return [for (final r in rows) MaterialStock.fromJson(r)];
  }

  static Future<List<ProductStock>> products() async {
    final rows = await _db.from('product_stock').select().order('name', ascending: true);
    return [for (final r in rows) ProductStock.fromJson(r)];
  }

  static Future<List<RecipeItem>> recipe(int productId) async {
    final rows = await _db
        .from('recipe_items')
        .select()
        .eq('product_id', productId)
        .order('id', ascending: true);
    return [for (final r in rows) RecipeItem.fromJson(r)];
  }

  static Future<List<Purchase>> purchases(DateTime from, DateTime to) async {
    final rows = await _db
        .from('purchase_list')
        .select()
        .gte('purchase_date', isoDate(from))
        .lte('purchase_date', isoDate(to))
        .order('purchase_date', ascending: false)
        .order('id', ascending: false);
    return [for (final r in rows) Purchase.fromJson(r)];
  }

  static Future<List<Production>> productions(DateTime from, DateTime to) async {
    final rows = await _db
        .from('production_list')
        .select()
        .gte('production_date', isoDate(from))
        .lte('production_date', isoDate(to))
        .order('production_date', ascending: false)
        .order('id', ascending: false);
    return [for (final r in rows) Production.fromJson(r)];
  }

  static Future<List<Sale>> sales(DateTime from, DateTime to) async {
    final rows = await _db
        .from('sale_list')
        .select()
        .gte('sale_date', isoDate(from))
        .lte('sale_date', isoDate(to))
        .order('sale_date', ascending: false)
        .order('id', ascending: false);
    return [for (final r in rows) Sale.fromJson(r)];
  }

  static Future<List<Adjustment>> adjustments(DateTime from, DateTime to) async {
    final rows = await _db
        .from('adjustment_list')
        .select()
        .gte('adjustment_date', isoDate(from))
        .lte('adjustment_date', isoDate(to))
        .order('adjustment_date', ascending: false)
        .order('id', ascending: false);
    return [for (final r in rows) Adjustment.fromJson(r)];
  }

  static Future<CashReport> cash() async {
    final data = await _db.rpc('report_cash');
    if (data == null) throw const NotAllowed();
    return CashReport.fromJson(data as Json);
  }

  static Future<List<DaySales>> days(DateTime from, DateTime to) async {
    final rows = await _db.rpc('report_days', params: {'p_from': isoDate(from), 'p_to': isoDate(to)}) as List;
    return [for (final r in rows) DaySales.fromJson(r as Json)];
  }

  static Future<PeriodReport> report(DateTime from, DateTime to) async {
    final params = {'p_from': isoDate(from), 'p_to': isoDate(to)};
    final results = await Future.wait<dynamic>([
      _db.rpc('report_products', params: params),
      _db.rpc('report_materials', params: params),
      _db.rpc('report_losses', params: params),
    ]);
    return PeriodReport(
      [for (final r in results[0] as List) ProductReport.fromJson(r as Json)],
      [for (final r in results[1] as List) MaterialReport.fromJson(r as Json)],
      (results[2] as num).toDouble(),
    );
  }

  static Future<void> savePurchase({
    int? id,
    required DateTime date,
    required int materialId,
    required double qty,
    required double total,
    required String note,
  }) => _save('purchases', id, {
    'purchase_date': isoDate(date),
    'material_id': materialId,
    'qty': qty,
    'total': total,
    'note': _clean(note),
  });

  static Future<void> saveSale({
    int? id,
    required DateTime date,
    required int productId,
    required double qty,
    required double price,
    required String note,
  }) => _save('sales', id, {
    'sale_date': isoDate(date),
    'product_id': productId,
    'qty': qty,
    'price': price,
    'note': _clean(note),
  });

  static Future<void> saveMaterial({
    int? id,
    required String name,
    required int unitId,
    required double minQty,
    required bool active,
  }) => _save('materials', id, {
    'name': name.trim(),
    'unit_id': unitId,
    'min_qty': minQty,
    'is_active': active,
  });

  static Future<void> saveAdjustment({
    required DateTime date,
    int? materialId,
    int? productId,
    required double qtyChange,
    required int reasonId,
    required String note,
  }) => _save('adjustments', null, {
    'adjustment_date': isoDate(date),
    'material_id': materialId,
    'product_id': productId,
    'qty_change': qtyChange,
    'reason_id': reasonId,
    'note': _clean(note),
  });

  static Future<void> saveProduction({
    int? id,
    required DateTime date,
    required int productId,
    required double qty,
    required String note,
    required List<Json> items,
  }) => _write(
    () => _db.rpc(
      'save_production',
      params: {
        'p_id': id,
        'p_date': isoDate(date),
        'p_product': productId,
        'p_qty': qty,
        'p_note': _clean(note),
        'p_items': items,
      },
    ),
  );

  static Future<void> saveProduct({
    int? id,
    required String name,
    required double price,
    required bool active,
    required List<Json> items,
  }) => _write(
    () => _db.rpc(
      'save_product',
      params: {'p_id': id, 'p_name': name, 'p_price': price, 'p_active': active, 'p_items': items},
    ),
  );

  static Future<Lookup> addUnit(String name) async {
    final row = await _db.from('units').insert({'name': name.trim()}).select().single();
    return Lookup.fromJson(row);
  }

  static Future<void> delete(String table, int id) => _write(() async {
    final rows = await _db.from(table).delete().eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowed();
  });

  static Future<void> _save(String table, int? id, Json values) => _write(() async {
    if (id == null) {
      await _db.from(table).insert(values);
      return;
    }
    final rows = await _db.from(table).update(values).eq('id', id).select('id');
    if (rows.isEmpty) throw const NotAllowed();
  });
}

class NotAllowed implements Exception {
  const NotAllowed();
}

class UserServiceError implements Exception {
  const UserServiceError(this.code);

  final String code;
}

String errorText(Object error) {
  if (error is NotAllowed) return 'الحساب ده مالوش صلاحية للعملية دي';
  if (error is UserServiceError) {
    return switch (error.code) {
      'email_exists' || 'user_already_exists' => 'اسم المستخدم ده مستعمل قبل كده',
      'weak_password' => 'كلمة السر ضعيفة، اختار كلمة أقوى',
      'bad_email' || 'email_address_invalid' || 'validation_failed' => 'اسم المستخدم غير مقبول',
      'not_allowed' => 'الحساب ده مالوش صلاحية للعملية دي',
      'self_lock' => 'مينفعش تحذف حسابك',
      'bad_request' => 'وظيفة users على Supabase نسخة قديمة، انشر النسخة الجديدة',
      'unavailable' => 'خدمة المستخدمين مش متاحة، تأكد إن وظيفة users منشورة على Supabase',
      _ => 'تعذر حفظ المستخدم: ${error.code}',
    };
  }
  if (error is AuthException) {
    if (error.code == 'invalid_credentials') return 'اسم المستخدم أو كلمة السر غير صحيحة';
    if (error is AuthRetryableFetchException) return 'تعذر الاتصال، تأكد من الإنترنت وحاول تاني';
    return 'تعذر تسجيل الدخول: ${error.message}';
  }
  if (error is PostgrestException) {
    if (error.message == 'self_lock') return 'مينفعش توقف حسابك أو تشيل منه الإدارة';
    if (error.message == 'recipe_missing') return 'المنتج ده مالوش وصفة، سجل الوصفة الأول';
    return switch (error.code) {
      'PGRST202' => 'قاعدة البيانات محتاجة تحديث، شغّل آخر ملف SQL من مجلد supabase',
      '23505' => 'الاسم ده مسجل قبل كده',
      '23503' => 'لا يمكن الحذف لأن عليه حركات مسجلة، ممكن توقفه بدل الحذف',
      '42501' => 'الحساب ده مالوش صلاحية للعملية دي',
      _ => 'حصل خطأ: ${error.message}',
    };
  }
  return 'تعذر الاتصال، تأكد من الإنترنت وحاول تاني';
}
