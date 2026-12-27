---
title: "RBS 基礎編 4: bot は何の略?"
---

::: summary この話の内容
何でも入る型 `top` と、何も入らない型 `bot` を比べよう。`case` の書き忘れを見つける練習もするよ。
:::

## 1. ロボットではない

**ミナ**: Ruby に最初からある `exit` の RBS を見てみたら、知らない型が出てきた。

```rbs
def exit: (?int | bool status) -> bot
```

**ミナ**: 返り値の `bot` って、ロボット?

**ミナ**: :question:

**ハル**: 残念、ロボットじゃない。**bottom** の略で、「いちばん下」という意味だよ。

**ミナ**: 何の下?

**ハル**: 型には、広い型と狭い型がある。広いほうを上にして並べたときの、いちばん下。

**ハル**: 本物の RBS では、`def` のあとに `self?.` という印がつく。ここでは省いた。`int` は「整数として使えるもの」。

## 2. 広い型と狭い型

**ハル**: 型を、値を入れる箱だと思ってみよう。`String` の箱に入るのは?

**ミナ**: 文字列。

**ハル**: `String | Integer` の箱は?

**ミナ**: 文字列か整数。`String` の箱より、たくさんの値が入る。

**ハル**: それが「広い」。どんどん広くしていくと、最後は何でも入る箱になる。それが `top`。
逆に、どんどん狭くしていくと?

**ミナ**: 何も入らない箱?

**ハル**: 正解。それが `bot`。

```mermaid
flowchart TD
  T["top: 何でも入る"] --> U["String | Integer"]
  U --> S["String"]
  U --> I["Integer"]
  S --> B["bot: 何も入らない"]
  I --> B
```

## 3. 返ってこないメソッド

**ミナ**: 何も入らない箱なんて、何に使うの?

**ハル**: `exit` を呼ぶと、プログラムはどうなる?

**ミナ**: そこで終わる。……あ、返り値を受け取る人がいない!

**ハル**: そう。返り値の箱に何も入れられないのは、「このメソッドは返ってこない」という意味。

**ミナ**: `nil` を返すのとは違うの?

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

**ミナ**: 「`name` は `nil` かもしれない」。でも、`nil` なら前の行の `fail!` で止まるよ?

**ハル**: 人にはわかる。でも Steep は、`fail!` を呼ぶ行では RBS だけを読む。中身は見に行かない。
`void` からわかるのは、「値は使わないで」だけ。返ってこないとは、どこにも書いていない。

**ハル**: では、`bot` と書いてみよう。

```rbs
def fail!: (String message) -> bot
```

**ミナ**: 何も言われなくなった!

**ハル**: 「`fail!` は返ってこない」とわかったからだよ。`upcase` の行に来たなら、`name` は `nil` ではない。

**ミナ**: うそを書いたら? 本当は返ってくるのに、`bot` とか。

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

**ミナ**: 何も入らない箱で受け取る……って、何も渡せないよ?

**ハル**: それが狙い。「ここに値が来るはずがない」という印になる。
お祭りの売店で、注文の状態を表示してみよう。

::: pin
```ruby
# lib/order_label.rb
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

**ハル**: 注文を表す `Order` の型を `sig/order.rbs` に書こう。文字列をそのまま書くと、その文字列だけを表す型になるよ。

```rbs
class Order
  def status: () -> ("pending" | "paid" | "shipped")?
end
```

**ハル**: 自分の `sig/` には、こう書いておく。

```rbs
class OrderLabel
  def text: (Order order) -> String
  def never: (bot value) -> bot
end
```

**ハル**: [Steep の練習](rbs-check.md)と同じ設定で `steep check` を試そう。指摘の一部を折り返して載せるね。

```
lib/order_label.rb:9:15: [error]
Cannot pass a value of type `"shipped"`
as an argument of type `bot`
```

**ミナ**: `"shipped"` を書き忘れてる!

**ハル**: Steep は `case` を上から読んで、変数 `status` にありえる値から、`when` に書いたものを 1 つずつ外していく。
全部外れたら、`else` に来る値は 1 つもない。それが `bot`。だから `never` に渡せる。

**ミナ**: `"shipped"` が残っていると、`bot` じゃないから渡せないんだ。

**ミナ**: `when "shipped"` を足したら、エラーが消えた。

**ハル**: 今度は RBS の `"shipped"` の後ろに `| "canceled"` を足したら、どの値が残る?

**ミナ**: 値を増やすと、直す `case` を教えてくれるんだ!

**ハル**: +👍

**ハル**: ただし、引数の `order` が `untyped` だと、`status` も `untyped` になって、Steep は何も見つけない。`never` の例外は、動かしたときにしか出ない。

::: unpin
:::

::: summary ミナのまとめ
- 型には広い、狭いがある。何でも入るのが `top`、何も入らないのが `bot`。
- 返り値が `bot` なら、「返ってこない」。
- 引数が `bot` なら、「ここに値が来るはずがない」。`case` の書き忘れが見つかる。
:::

**ミナ**: 何でも入る `top` は、`untyped` と同じこと?

**ハル**: 似て見えるけど、かなり違う。[次の話](anything.md) で見よう。
