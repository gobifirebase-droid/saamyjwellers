/// Central catalog of Firestore collection / document paths so no
/// repository ever hardcodes a path string in more than one place.
class FirestorePaths {
  const FirestorePaths._();

  static const users = 'users';
  static const products = 'products';
  static const rates = 'rates';
  static const currentRateDoc = 'current';
  static const rateHistory = 'rate_history';
  static const banners = 'banners';
  static const orders = 'orders';
  static const storeOrders = 'store_orders';
  static const enquiries = 'enquiries';
  static const pawnTickets = 'pawn_tickets';

  static const meta = 'meta';
  static const productCodeCounterDoc = 'product_code_counter';
  static const pawnTicketCounterDoc = 'pawn_ticket_counter';
  static const catalogDisplayDoc = 'catalog_display';
  static const shopSettingsDoc = 'shop_settings';

  static const accounting = 'accounting';
  static const accountingCurrentDoc = 'current';
  static const accountingHistoryDoc = 'history';
  static const accountingSalesSubcollection = 'sales';
  static const accountingExpensesSubcollection = 'expenses';
  static const accountingHistoryDaysSubcollection = 'days';
}
