/// [names] with repeats grouped, in the order they first appear:
/// `Thêm chả, Thêm chả, Thêm thịt` becomes `Thêm chả x2, Thêm thịt`.
///
/// An order carries an amount of a topping as repeats (the server prices each
/// one), so every screen that lists toppings uses this. The "x" is the plain
/// letter: the transfer note drops anything that isn't simple text, "×" too.
///
/// [each] is the word for "per dish" ("mỗi phần"), given when there are
/// several of the dish: "2× Xôi thịt, Thêm chả x2" could otherwise be read as
/// two or as four. It is only added to repeated names.
List<String> countedNames(Iterable<String> names, {String? each}) {
  final counts = <String, int>{};
  for (final name in names) {
    counts[name] = (counts[name] ?? 0) + 1;
  }
  return [
    for (final MapEntry(key: name, value: count) in counts.entries)
      if (count == 1)
        name
      else
        each == null ? '$name x$count' : '$name x$count ($each)',
  ];
}
