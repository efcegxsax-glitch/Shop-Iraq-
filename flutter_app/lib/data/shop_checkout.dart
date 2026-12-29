import 'auth.dart';
import 'points.dart';

/// Admin-granted permanent Premium has a grant time and no expiration.
/// A malformed expiration must never turn into a permanent subscription.
bool shopPremium(Object? value, int now) {
  if (value is! Map) return false;
  final end = value['until'];
  return end is num ? end > now : end == null && value['at'] is num;
}

class ShopWallet {
  const ShopWallet(this.premium, this.balance);
  final bool premium;
  final int balance;
  bool covers(int amount) => premium && amount > 0 && balance >= amount;
}

enum ShopIssue { account, premium, balance, failed }

/// Reads are authenticated, with no preference/cache fallback for spending.
class ShopCheckout {
  const ShopCheckout();
  String? get uid => Auth.instance.uid;
  Future<ShopWallet> wallet(String owner) async {
    final values = await Future.wait<dynamic>([
      Auth.instance.getAs('premium/$owner'),
      Auth.instance.getAs('users/$owner/points'),
      Points.instance.syncClock(),
    ]);
    if (uid != owner) throw StateError('Account changed');
    final amount = values[1];
    return ShopWallet(
      shopPremium(values[0], Points.instance.now()),
      amount is num ? amount.toInt() : 0,
    );
  }

  Future<bool> cash(Map<String, dynamic> updates) =>
      Auth.instance.patchAs('', updates);

  Future<bool> spend(
    int price,
    String id,
    Map<String, dynamic> updates,
  ) async =>
      await Points.instance.add(
        -price,
        reject: true,
        spend: 's:$id',
        extra: updates,
      ) !=
      null;

  /// Recheck the account and entitlement just before the atomic order/debit.
  /// A failed points payment must never silently become a cash purchase.
  Future<ShopIssue?> submit(String id, Map<String, dynamic> order) async {
    final owner = uid;
    if (owner == null || order['u'] != owner) return ShopIssue.account;
    final changes = <String, dynamic>{
      'shopOrders/$id': order,
      'shopMine/$owner/$id': true,
    };
    try {
      if (order['pay'] == 'cash') {
        return await cash(changes) ? null : ShopIssue.failed;
      }
      final price = order['totalP'];
      if (order['pay'] != 'points' || price is! int || price <= 0) {
        return ShopIssue.failed;
      }
      final current = await wallet(owner);
      if (uid != owner) return ShopIssue.account;
      if (!current.premium) return ShopIssue.premium;
      if (!current.covers(price)) return ShopIssue.balance;
      return await spend(price, id, changes) ? null : ShopIssue.failed;
    } catch (_) {
      return uid == owner ? ShopIssue.failed : ShopIssue.account;
    }
  }
}
