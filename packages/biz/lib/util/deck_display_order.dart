import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 两个卡组入口共享显示顺序；云卡组使用稳定 ID，不受重名影响。
abstract final class DeckDisplayOrder {
  static const key = 'decks.local.display_order';
  static final changed = ValueNotifier<int>(0);
  static Future<List<String>> load() async =>
      (await SharedPreferences.getInstance()).getStringList(key) ?? [];
  static Future<void> save(List<String> order) async {
    await (await SharedPreferences.getInstance()).setStringList(key, order);
    changed.value++;
  }

  static List<T> sort<T>(
    Iterable<T> items,
    List<String> order,
    String Function(T) keyOf,
  ) {
    final result = items.toList();
    final original = {
      for (var i = 0; i < result.length; i++) keyOf(result[i]): i,
    };
    int rank(T item) {
      final i = order.indexOf(keyOf(item));
      return i < 0 ? order.length + original[keyOf(item)]! : i;
    }

    return result..sort((a, b) => rank(a).compareTo(rank(b)));
  }
}
