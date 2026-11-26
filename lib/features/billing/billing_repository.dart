import 'package:supabase_flutter/supabase_flutter.dart';

class Plan {
  const Plan({required this.id, required this.name, required this.priceMwk, required this.days});
  final String id;
  final String name;
  final int priceMwk;
  final int days;
}

class BillingSummary {
  const BillingSummary({required this.status, required this.hasAccess, this.trialEndsAt, this.planId, this.periodEnd});
  final String status; // trialing | active | past_due | expired | canceled
  final bool hasAccess;
  final DateTime? trialEndsAt;
  final String? planId;
  final DateTime? periodEnd;

  factory BillingSummary.fromMap(Map<String, dynamic> m) => BillingSummary(
        status: m['status'] as String,
        hasAccess: (m['has_access'] as bool?) ?? false,
        trialEndsAt: m['trial_ends_at'] == null ? null : DateTime.parse(m['trial_ends_at'] as String).toLocal(),
        planId: m['plan_id'] as String?,
        periodEnd: m['current_period_end'] == null ? null : DateTime.parse(m['current_period_end'] as String).toLocal(),
      );
}

class Payment {
  const Payment({required this.id, required this.planId, required this.amount, required this.status, required this.createdAt, this.operator, this.last4, this.reference, this.failureReason});
  final String id;
  final String planId;
  final int amount;
  final String status;
  final DateTime createdAt;
  final String? operator;
  final String? last4;
  final String? reference;
  final String? failureReason;

  factory Payment.fromMap(Map<String, dynamic> m) => Payment(
        id: m['id'] as String,
        planId: m['plan_id'] as String,
        amount: m['amount_mwk'] as int,
        status: m['status'] as String,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        operator: m['operator_name'] as String?,
        last4: m['mobile_last4'] as String?,
        reference: (m['provider_ref'] ?? m['charge_id']) as String?,
        failureReason: m['failure_reason'] as String?,
      );
}

class MobileOperator {
  const MobileOperator(this.refId, this.name);
  final String refId;
  final String name;
}

class BillingRepository {
  BillingRepository(this._client);
  final SupabaseClient _client;

  Future<BillingSummary> summary() async {
    final res = await _client.rpc('billing_summary');
    return BillingSummary.fromMap(Map<String, dynamic>.from(res as Map));
  }

  Future<List<Plan>> plans() async {
    final rows = await _client.from('plans').select().eq('is_active', true).order('sort_order');
    return rows
        .map<Plan>((r) => Plan(id: r['id'] as String, name: r['name'] as String, priceMwk: r['price_mwk'] as int, days: r['duration_days'] as int))
        .toList();
  }

  Future<List<Payment>> payments({DateTime? before}) async {
    var q = _client.from('payments').select();
    if (before != null) q = q.lt('created_at', before.toUtc().toIso8601String());
    final rows = await q.order('created_at', ascending: false).limit(15);
    return rows.map<Payment>((r) => Payment.fromMap(r)).toList();
  }

  Future<Payment?> payment(String id) async {
    final row = await _client.from('payments').select().eq('id', id).maybeSingle();
    return row == null ? null : Payment.fromMap(row);
  }

  Future<List<MobileOperator>> operators() async {
    final res = await _client.functions.invoke('paychangu-charge', body: {'action': 'operators'});
    final list = (res.data is Map ? res.data['operators'] : null) as List? ?? const [];
    return list.map((o) => MobileOperator(o['ref_id'] as String, o['name'] as String)).toList();
  }

  /// Returns the new payment id. The phone shows a prompt the person approves.
  Future<String> charge({required String planId, required MobileOperator operator, required String mobile}) async {
    final res = await _client.functions.invoke('paychangu-charge', body: {
      'action': 'charge',
      'plan_id': planId,
      'operator_ref_id': operator.refId,
      'operator_name': operator.name,
      'mobile': mobile,
    });
    return (res.data as Map)['payment_id'] as String;
  }

  /// Asks the server to check with PayChangu directly (covers a missed webhook).
  Future<String> verify(String paymentId) async {
    final res = await _client.functions.invoke('paychangu-charge', body: {'action': 'verify', 'payment_id': paymentId});
    return (res.data as Map)['status'] as String;
  }
}
