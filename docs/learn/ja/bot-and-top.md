---
title: "RBS 発展編 1: bot は何の略?"
---

::: summary この話の内容
RBS の続き。第5話まで読んだらどうぞ。何でも入る型 `top` と、何も入らない型 `bot` の話。何も入らない型を使うと、`case` の書き忘れが見つかる。
:::

## 1. ロボットではない

**ソラ**: Ruby に最初からある `exit` の RBS を見てみたら、知らない型が出てきた。

```rbs
def exit: (?int | bool status) -> bot
```

**ソラ**: 返り値の `bot` って、ロボット?

**ソラ**: :question:

**ハル**: 残念、ロボットじゃない。**bottom** の略で、「いちばん下」という意味だよ。

**ソラ**: 何の下?

**ハル**: 型には、広い型と狭い型がある。広いほうを上にして並べたときの、いちばん下。

::: note
本物の RBS では、`def` のあとに `self?.` という印がつく。ここでは省いた。`int` は「整数として使えるもの」。
:::

## 2. 広い型と狭い型

**ハル**: 型を、値を入れる箱だと思ってみよう。`String` の箱に入るのは?

**ソラ**: 文字列。

**ハル**: `String | Integer` の箱は?

**ソラ**: 文字列か整数。`String` の箱より、たくさんの値が入る。

**ハル**: それが「広い」。どんどん広くしていくと、最後は何でも入る箱になる。それが `top`。
逆に、どんどん狭くしていくと?

**ソラ**: 何も入らない箱?

**ハル**: 正解。それが `bot`。

```mermaid
flowchart TD
  T["top: 何でも入る"] --> U["String | Integer"]
  U --> S["String"]
  U --> I["Integer"]
  S --> B["bot: 何も入らない"]
  I --> B
```

::: big
何も入らない箱
:::

## 3. 返ってこないメソッド

**ソラ**: 何も入らない箱なんて、何に使うの?

**ハル**: `exit` を呼ぶと、プログラムはどうなる?

**ソラ**: そこで終わる。……あ、返り値を受け取る人がいない!

**ハル**: そう。返り値の箱に何も入れられないのは、「このメソッドは返ってこない」という意味。

**ソラ**: `nil` を返すのとは違うの?

**ハル**: 違う。`nil` なら、`nil` という値を持って返ってきて、次の行へ進む。`bot` なら、次の行へ進まない。

**ハル**: 必ず例外を出すメソッドも同じだよ。

::: pin
```ruby
# lib/label.rb
class Label
  def fail!(message)
    raise ArgumentError, message
  end

  def text(name)
    fail!("name がない") if name.nil?
    name.upcase
  end
end
```
:::

**ハル**: `text` の引数は `String?`。`fail!` の返り値を `void` と書いておくと、Steep はこう言う。

```
lib/label.rb:9:9: [error]
Type `(::String | nil)` does not have
method `upcase`
```

**ソラ**: 「`name` は `nil` かもしれない」。でも、`nil` なら前の行の `fail!` で止まるよ?

**ハル**: 人にはわかる。でも Steep は、`fail!` を呼ぶ行では RBS だけを読む。中身は見に行かない。
`void` からわかるのは、「値は使わないで」だけ。返ってこないとは、どこにも書いていない。

**ハル**: では、`bot` と書いてみよう。

```rbs
def fail!: (String message) -> bot
```

**ソラ**: 何も言われなくなった!

**ハル**: 「`fail!` は返ってこない」とわかったからだよ。`upcase` の行に来たなら、`name` は `nil` ではない。

**ソラ**: うそを書いたら? 本当は返ってくるのに、`bot` とか。

**ハル**: Steep が中身と見くらべる。`raise` の行を `puts message` に変えると、こうなる。

```
lib/label.rb:3:6: [error]
Cannot allow method body have type `nil`
because declared as type `bot`
```

::: unpin
:::

## 4. case の書き忘れ

**ハル**: `bot` は、引数にも書ける。`never`(決してない)という名前のメソッドを、自分で作ってみよう。

```rbs
def never: (bot value) -> bot
```

**ソラ**: 何も入らない箱で受け取る……って、何も渡せないよ?

**ハル**: それが狙い。「ここに値が来るはずがない」という印になる。
Shop アプリの注文で使ってみよう。

::: pin
```ruby
# app/services/order_label.rb
class OrderLabel
  def text(order)
    status = order.status
    case status
    when "pending" then "お支払い待ち"
    when "paid" then "発送の準備中"
    when nil then "下書き"
    else never(status)
    end
  end

  def never(value)
    raise "知らない値: #{value}"
  end
end
```
:::

**ハル**: 注文の `status` は、モデルに `enum` と書いてあるカラム。sigfactory は、入る文字列を 1 つずつ RBS に書く。

```rbs
def status: () -> ("pending" | "paid" | "shipped")?
```

**ハル**: 自分の `sig/` には、こう書いておく。

```rbs
class OrderLabel
  def text: (Order order) -> String
  def never: (bot value) -> bot
end
```

**ハル**: `sigfactory check` を動かすと?

```
app/services/order_label.rb:9:15: [error]
Cannot pass a value of type `"shipped"`
as an argument of type `bot`
```

**ソラ**: `"shipped"` を書き忘れてる!

**ハル**: Steep は `case` を上から読んで、変数 `status` にありえる値から、`when` に書いたものを 1 つずつ外していく。
全部外れたら、`else` に来る値は 1 つもない。それが `bot`。だから `never` に渡せる。

**ソラ**: `"shipped"` が残っていると、`bot` じゃないから渡せないんだ。

::: big accent
残りは書き忘れ
:::

**ソラ**: `when "shipped"` を足したら、エラーが消えた。

**ハル**: いいのは、このあと。`enum` に `"canceled"` を足して、`sigfactory rbs` で RBS を作り直すと、今度は `"canceled"` で同じエラーが出る。

**ソラ**: 値を増やすと、直す `case` を教えてくれるんだ!

**ハル**: +👍

**ハル**: ただし、引数の `order` が `untyped` だと、`status` も `untyped` になって、Steep は何も見つけない。`never` の例外は、動かしたときにしか出ない。

::: unpin
:::

::: note
発展編の書き方は、自分の `sig/` に書くためのもの。sigfactory が自分のコードを読んで書く型には、まだ `bot` は出てこない。上の `fail!` も、sigfactory が書くと `void` になる。`top` は、何でも渡せる引数につく。これは実験中の機能([第9話](what-it-needs.md))。
:::

::: summary ソラのまとめ
- 型には広い、狭いがある。何でも入るのが `top`、何も入らないのが `bot`。
- 返り値が `bot` なら、「返ってこない」。
- 引数が `bot` なら、「ここに値が来るはずがない」。`case` の書き忘れが見つかる。
:::

**ソラ**: 何でも入る `top` は、`untyped` と同じこと?

**ハル**: 似て見えるけど、かなり違う。[次の話](anything.md) で見よう。
