import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/cart_item.dart';
import '../models/user_model.dart';

class OrderService {
  OrderService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;
  static const _orders = 'orders';

  Future<String> placeOrder({
    required UserModel user,
    required List<CartItem> items,
  }) async {
    if (items.isEmpty) {
      throw Exception('Cart is empty.');
    }

    final total = items.fold<double>(0, (acc, item) => acc + item.lineTotal);
    final doc = _db.collection(_orders).doc();

    await doc.set({
      'userId': user.id,
      'username': user.username,
      'customerName': user.name,
      'items': items.map((e) => e.toMap()).toList(),
      'total': total,
      'status': 'placed',
      'createdAt': DateTime.now().toIso8601String(),
    });

    return doc.id;
  }
}
