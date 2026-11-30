import 'package:supabase_flutter/supabase_flutter.dart';

/// Someone who chatted about a listing and could be the buyer.
class ChatPartner {
  const ChatPartner({required this.buyerId, required this.name, this.avatarPath, required this.verified, required this.replied});

  final String buyerId;
  final String name;
  final String? avatarPath;
  final bool verified;

  /// Both people have written in the chat. Only then can the seller pick them.
  final bool replied;

  factory ChatPartner.fromMap(Map<String, dynamic> m) => ChatPartner(
        buyerId: m['buyer_id'] as String,
        name: (m['name'] as String?) ?? 'Student',
        avatarPath: m['avatar_path'] as String?,
        verified: (m['verified'] as bool?) ?? false,
        replied: (m['replied'] as bool?) ?? false,
      );
}

class DealInfo {
  const DealInfo({required this.id, required this.status, required this.sellerId, required this.buyerId, this.listingTitle});

  final String id;
  final String status; // pending | confirmed | declined | cancelled
  final String sellerId;
  final String buyerId;
  final String? listingTitle;

  factory DealInfo.fromMap(Map<String, dynamic> m) => DealInfo(
        id: m['id'] as String,
        status: m['status'] as String,
        sellerId: m['seller_id'] as String,
        buyerId: m['buyer_id'] as String,
        listingTitle: m['listing_title'] as String?,
      );
}

class ReviewableDeal {
  const ReviewableDeal({required this.id, this.listingId, this.listingTitle});

  final String id;
  final String? listingId;
  final String? listingTitle;

  factory ReviewableDeal.fromMap(Map<String, dynamic> m) =>
      ReviewableDeal(id: m['id'] as String, listingId: m['listing_id'] as String?, listingTitle: m['listing_title'] as String?);
}

/// Confirmed deals: the seller marks a listing sold to a chat partner, the buyer confirms,
/// and only then can the buyer review. All rules are enforced in the database.
class DealsRepository {
  DealsRepository(this._client);
  final SupabaseClient _client;

  Future<List<ChatPartner>> chatPartners(String listingId) async {
    final rows = await _client.rpc('chat_partners', params: {'p_listing': listingId}) as List;
    return rows.map((r) => ChatPartner.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  Future<void> markSoldTo(String listingId, String buyerId) => _client.rpc('mark_sold_to', params: {'p_listing': listingId, 'p_buyer': buyerId});

  Future<DealInfo?> dealForConversation(String conversationId) async {
    final rows = await _client.rpc('deal_for_conversation', params: {'p_conv': conversationId}) as List;
    if (rows.isEmpty) return null;
    return DealInfo.fromMap(Map<String, dynamic>.from(rows.first as Map));
  }

  Future<void> confirm(String dealId, {required bool accept}) => _client.rpc('confirm_deal', params: {'p_deal': dealId, 'p_accept': accept});

  Future<void> cancel(String dealId) => _client.rpc('cancel_deal', params: {'p_deal': dealId});

  Future<List<ReviewableDeal>> reviewableDeals(String sellerId) async {
    final rows = await _client.rpc('reviewable_deals', params: {'p_seller': sellerId}) as List;
    return rows.map((r) => ReviewableDeal.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  /// Reviews are published right away.
  /// A review needs no purchase. [dealId] is optional and only marks it as a verified purchase.
  Future<String> submitReview({required String sellerId, String? dealId, String? listingId, required int rating, String? comment}) async {
    final res = await _client.rpc('submit_review', params: {
      'p_seller': sellerId,
      'p_deal': dealId,
      'p_listing': listingId,
      'p_rating': rating,
      'p_comment': (comment ?? '').trim().isEmpty ? null : comment!.trim(),
    });
    return res as String;
  }
}
