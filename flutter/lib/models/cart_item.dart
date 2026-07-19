import 'product_model.dart';

class CartItem {
  final ProductModel product;
  int quantity;

  CartItem({required this.product, this.quantity = 1});

  double get lineTotal => product.finalPrice * quantity;

  Map<String, dynamic> toMap() {
    return {
      'productId': product.id,
      'productCode': product.displayProductId,
      'price': product.finalPrice,
      'quantity': quantity,
      'imageEmoji': product.imageEmoji,
    };
  }
}
