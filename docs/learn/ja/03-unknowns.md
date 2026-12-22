---
title: "使ってみる 第3話: 「調べられない」を減らす"
---

::: summary この話の内容
ソラが書いた新しいクラスは、sigfactory に「調べられない」と言われる。RBS を 1 か所だけ書いて、調べられるようにする話。
:::

## 1. 調べられない?

**ソラ**: 贈りもの用のラベルを作るクラスを書いたよ。

::: pin
```ruby
class GiftLabel
  def initialize(order)
    @order = order
  end

  def to_s = "For #{@order.customer.name}"
  def note = @order.nots
end
```
:::

**ソラ**: `check` したら、こう言われたよ。

```
[warning] Steep cannot check the call
to `nots`: its receiver is untyped
```

**ハル**: `@order` に何が入るか、わからないんだ。だから `@order.nots` が正しいかも、わからない。

**ソラ**: 名前が `order` なんだから、`Order` だよ。

**ハル**: 人にはそう見える。でも、名前は約束ではないよね。
`@order` に、番号だけを渡す人がいるかもしれない。

**ハル**: この「わからない」を **`untyped`** と呼ぶ。間違いとは言わず、「ここは調べていないよ」と知らせてくれる。

::: big
調べていないと言う
:::

## 2. 1 か所だけ教える

**ソラ**: どうやって教えるの?

**ハル**: `sig/` の下に、短い RBS を書く。

```rbs
# sig/gift_label.rbs
class GiftLabel
  @order: Order

  def initialize: (Order order) -> void
  def to_s: () -> String
  def note: () -> String?
end
```

**ソラ**: 「`@order` は `Order`」。読めるね。

**ソラ**: でも、sigfactory が RBS を作り直したら、上書きされない?

**ハル**: されない。sigfactory が書くのは `sig/sigfactory/` の中だけ。
`sig/` のほかの場所にあるファイルは、読むだけだよ。

**ハル**: だから、自分の RBS は `sig/sigfactory/` の外に置く。もし中に置いても、消さずに「別の場所に移して」と言って止まる。

**ハル**: もう一度 `check` すると?

```
6:36: [error] Type `(::Customer | nil)`
  does not have method `name`
7:20: [error] Type `::Order`
  does not have method `nots`
```

**ソラ**: 間違いが 2 つも出た! `nots` は `note` の打ち間違いだ。

**ソラ**: もう 1 つは……お客さんが `nil` かもしれない?

**ハル**: 注文が残っていて、お客さんだけ消えていることがある。このアプリのデータベースには、それを止める決まり(外部キー)がないんだ。

**ソラ**: `@order.customer&.name` にして、`note` も直した。

```
0 diagnostics (63 in the baseline)
```

**ハル**: +🎉

**ソラ**: 教えたのは注文の型だけなのに、お客さんのことまで調べてくれた。

**ハル**: `Order` のことは、もう sigfactory が全部書いているからね。
1 か所わかると、その先が調べられる。

::: unpin
:::

## 3. どこから教える?

**ハル**: 困ったら、sigfactory に聞くといい。

| 知りたいこと | コマンド |
| --- | --- |
| 何が、なぜわからないか | `sigfactory untyped` |
| 調べられなかった `where` など | `sigfactory unchecked` |
| 型がついた割合 | `sigfactory stats` |

**ハル**: たとえば `unchecked` は、こう言う。

```
where is not checked: @customer.orders
is untyped; Restock declares no type
for @customer; Coupon, Customer, and
GiftCoupon answer orders
```

**ソラ**: 「`orders` を持っているのは、この 3 つ」とヒントもくれるんだ。

**ハル**: でも、勝手に 1 つに決めたりはしない。決めるのはソラ。

**ソラ**: 全部のクラスに、書かないといけないのかな。

**ハル**: それは目指していない。人が書くものを、ほとんどなくすのが目標だよ。

**ハル**: コードの中身から型を読み取る機能もある。まだ最初はオフだけどね。
[第6話](06-your-own-code.md) で話すよ。

::: summary ソラのまとめ
- `untyped` は「わからない」。調べていない場所も、ちゃんと知らせてくれる。
- `sig/` に短い RBS を書くと、その先まで調べられるようになる。
- 迷ったら `sigfactory untyped` と `sigfactory unchecked` を見る。
:::

**ソラ**: 使えるようになった! でも、`Order` のことをどうして全部知っているの?

**ハル**: ここからは、しくみの話。[次の話](04-the-running-app.md) へどうぞ。
