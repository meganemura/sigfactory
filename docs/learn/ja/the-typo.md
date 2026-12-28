---
title: "はじめに 第1話: 最後の注文がないときは?"
---

::: summary この話の内容
エージェントが書き、ソラがレビューしたコード。あるお客さんの画面を開くと、なぜエラーになるんだろう?
:::

## 1. レビューでは気づかなかった

**ソラ**: Shop アプリで「最後の注文の金額を表示して」って、コードを書いてくれる AI エージェントに頼んだよ。返ってきたのがこの 2 行。

```ruby
customer = Customer.first!
customer.last_order.total
```

**ソラ**: 私もレビューしたよ。`first!` でお客さんを取って、最後の注文の金額を出す。いつものお客さんで試したら、ちゃんと表示されたんだ。

**ソラ**: ところが、最初のお客さんをまだ何も買っていない人に替えて試したら、画面を開くときに止まったんだ。

**ハル**: エラーを見せてくれる?

```
NoMethodError: undefined method 'total' for nil
```

**ソラ**: `nil` は「値がない」ってことだよね。お客さんはいるよ?

**ハル**: うん。ないのは注文だよ。`.total` のすぐ左を見て。金額を聞いている相手は、`customer.last_order` が返した値なんだ。

## 2. 動かす前に見つける

**ソラ**: レビューのときは、注文がある人しか思い浮かべてなかった。次は画面を開く前に気づきたいな。

**ハル**: そこで `sigfactory check` を使おう。`app/services/receipt.rb` にこう書いたよ。

```ruby
class Receipt
  def amount
    customer = Customer.first!
    customer.last_order.total
  end
end
```

**ハル**: `bundle exec sigfactory check` の出力から、この呼び出しへの指摘を抜き出したよ。

```
app/services/receipt.rb:4:24: [error]
Type `(::Order | nil)` does not have method `total`
```

**ソラ**: 4 行目の `total` だ。`Order | nil` は「注文か、注文なし」ってこと?

**ハル**: そう。注文には `total` があるけど、`nil` にはない。注文がないときは何を表示したい?

**ソラ**: 「注文なし」って出したいから、金額も `nil` で返したいな。

```ruby
customer.last_order&.total
```

**ハル**: `&.` は左が `nil` なら呼び出しを飛ばして `nil` を返すよ。注文があれば金額が返る。この行の指摘も消えたね。

**ソラ**: お客さんが 1 人もいなかったら?

**ハル**: それなら先に `first!` が例外を出すよ。今回直したのは注文がない場合だね。

## 3. 注文がないかもしれないと分かる理由

**ハル**: 別のファイルを見よう。`Customer` に関連(association)がこう書いてある。

```ruby
has_one :last_order, -> { order(placed_at: :desc) }, class_name: "Order"
```

**ソラ**: 注文を新しい順に並べて 1 件取るんだね。

**ハル**: うん。Rails の `has_one` は相手がなければ `nil` を返す。sigfactory はアプリを起動して関連を調べ、メソッドが返す値の種類、つまり型(type)を RBS という言葉で書くよ。

```rbs
%a{pure} def last_order: () -> ::Order?
```

**ソラ**: 矢印の右の `::Order?`、最後の `?` が「ないかもしれない」なんだ!

**ハル**: そう。型チェッカー(type checker)の Steep が型とコードを見比べる。`sigfactory check` が Steep を動かすから、注文を表示する処理を走らせる前に分かるんだ。

**ソラ**: ほかにも呼ぶ相手を取り違えやすいところはある?

| 呼び出し | 途中の値 | 直し方の例 |
| --- | --- | --- |
| `customer.last_order.total` | 注文か `nil` | 注文がなければ `last_order&.total` で `nil` を返す |
| `customer.email.upcase` | 文字列か `nil` | アドレスがなければ `email&.upcase` で `nil` を返す |
| `Order.where(status: "paid").total` | 注文の集まり | 最初の 1 件が必要なら `first!` で取り出す。0 件なら例外になる |

**ハル**: どれも Shop アプリで試したよ。ただ、呼ぶ相手の型が `untyped`（型が分からない）なら、この検査はできないよ。

## 4. この先の道

**ソラ**: RBS も型も、聞いたことがあるくらいなんだけど……。

**ハル**: 大丈夫。全部ゼロから話すよ。

| 話 | 内容 |
| --- | --- |
| [第2話（型の基本）](what-is-a-type.md) [第3話（RBSの読み方）](reading-rbs.md) | RBS をゼロから |
| [第4話（アプリへの導入）](your-app.md) [第5話（untypedを減らす）](unknowns.md) | 自分のアプリで使ってみる |
| [第6話（アプリの起動と型）](the-running-app.md) [第7話（Railsのメソッド）](rails-methods.md) [第8話（自分のコードの型推論）](your-own-code.md) [第9話（引数に必要な型）](what-it-needs.md) | sigfactory のしくみ |
| [第10話（テストと証明）](test-and-proof.md) [第11話（Leanの定理の読み方）](reading-lean.md) [第12話（証明できた範囲）](what-is-proved.md) | Lean をゼロから。sigfactory が何を証明しているか |
| [第13話（現在の到達点）](how-far.md) [第14話（今後の目標）](the-road.md) | 今どこまで来て、どこへ向かうか |
| [第15話（エージェントの型を確かめる）](a-promise.md) | エージェントが書いた型を確かめる |
| [RBS 基礎編](rbs-first.md) | 型宣言を一つ書くところから |
| [Lean 基礎編](lean-first.md) | 計算から証明まで |
| [RBS × Lean](reuse-a-theorem.md) | 名札を例に定理を使い回す |
| [sigfactory 実例集](prove-a-contract.md) | Rails の契約を証明する |

**ハル**: RBS を知っている人や、早く使ってみたい人は、[第4話（アプリへの導入）](your-app.md) に飛んでもいい。
入れるかどうかを決めたいなら、[第4話（アプリへの導入）](your-app.md)のあとに [第13話（現在の到達点）](how-far.md) と [第14話（今後の目標）](the-road.md) を読んで。

::: summary ソラのまとめ
- メソッドを呼ぶ直前の値を見よう。注文なら `total` が呼べる。
- `nil` も返る型なら、その場合にどうするかを決める。
- `untyped` の値への呼び出しは検査されない。
:::

**ソラ**: まずは、RBS が何なのかを知りたい。

**ハル**: :nod:

**ハル**: では、[次の話](what-is-a-type.md) で「型」から始めよう。
