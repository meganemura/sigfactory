---
title: "使ってみる 第5話: 「調べられない」を減らす"
---

::: summary この話の内容
ソラが書いた新しいクラスは、sigfactory に「調べられない」と言われる。短い RBS を 1 つ書いて、調べられるようにする話。
:::

## 1. 調べられない?

**ソラ**: 「調べられません」と言われたのは、このクラス。ギフト用のラベルを作るんだ。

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

**ソラ**: `check` の警告を一つ見て。場所を省いて途中で改行したよ。

```
[warning] Steep cannot check the call
to `nots`: its receiver is untyped
```

**ハル**: 同じお知らせが、`customer` と `name` にも出る。ここでは 1 つだけ見よう。

**ハル**: 「`nots` を呼んでいる相手の型が、わからない」。
相手は `@order` だね。何が入るかわからないから、`@order.nots` が正しいかも、わからない。

**ソラ**: 名前が `order` なんだから、`Order` だよ。

**ハル**: 人にはそう見える。でも、名前は約束ではないよね。
`@order` に、番号だけを渡す人がいるかもしれない。

**ハル**: [第3話（RBSの読み方）](reading-rbs.md)の **`untyped`** だね。sigfactory は間違いとは言わず、「ここは調べていないよ」と知らせてくれる。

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

**ソラ**: 「`@order` は `Order`」。もう読める!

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

**ハル**: ファイル名は省いたよ。`6:36` は、6 行目の 36 文字目。

**ソラ**: 間違いが 2 つも出た! `nots` は `note` の打ち間違いだ。

**ソラ**: もう 1 つは……`Customer` が `nil` かもしれない?

**ハル**: `Order` が残っていて、`Customer` だけ消えていることがある。このアプリのデータベースには、それを止める決まり(外部キー)がないんだ。

**ハル**: `customer_id` は `null: false` だから、あとは外部キーをつければ、データベースが守ってくれる。すると `nil` の可能性が消えて、この指摘も出なくなる。

**ソラ**: 今回は `@order.customer&.name` にして、`note` も直した。

```
0 diagnostics (31 in the baseline)
```

**ハル**: :ok:

**ソラ**: 教えたのは `Order` の型だけなのに、`Customer` のことまで調べてくれた。

**ハル**: `Order` のことは、もう sigfactory が全部書いているからね。
1 か所わかると、その先が調べられる。

**ソラ**: もし、わたしが書いた RBS のほうが間違っていたら?

**ハル**: 調べられる場所でコードと食い違えば、[第2話（型の基本）](what-is-a-type.md)のように教えてくれる。
起動したアプリと合わないとき、たとえば、ないメソッドを書いたときも教えてくれる。

**ソラ**: 同じメソッドを、sigfactory も書いていたら?

**ハル**: ソラが書いたものは、sigfactory は書かない。ぶつからないよ。

::: unpin
:::

## 3. どこから教える?

**ハル**: 困ったら、sigfactory に聞くといい。

| 知りたいこと | コマンド |
| --- | --- |
| 何が、なぜわからないか | `sigfactory untyped` |
| どこに 1 行書くと効きそうか(目安) | `sigfactory untyped --lines` |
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

**ハル**: コードの中身から型を読み取る機能もある。初期設定では、まだオフだけどね。
[第8話（自分のコードの型推論）](your-own-code.md) で話すよ。

::: summary ソラのまとめ
- `untyped` は「わからない」。調べていない場所も、ちゃんと知らせてくれる。
- `sig/` に短い RBS を書くと、その先まで調べられるようになる。
- どこに書くか迷ったら `sigfactory untyped --lines` を見る。
:::

**ソラ**: 使えるようになった! でも、`Order` のことをどうして全部知っているの?

**ハル**: ここからは、しくみの話。[次の話](the-running-app.md) へどうぞ。
