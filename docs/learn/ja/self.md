---
title: "RBS 発展編 4: self を返す"
---

::: summary この話の内容
かごに続けて `add` を呼べるのは、`add` がかご自身を返すから。その返り値を、クラスの名前ではなく `self` と書く理由の話。
:::

## 1. つなげて書く

**ソラ**: かごに入れるところを、つなげて書けるようにしたよ。

::: pin
```ruby
# lib/basket.rb
class Basket
  def initialize
    @items = []
  end

  def add(item)
    @items << item
    self
  end
end

class GiftBasket < Basket
  def wrap(color)
    @color = color
    self
  end
end
```
:::

```ruby
Basket.new.add("mug").add("tea")
```

**ハル**: `add` が最後に `self`、つまり自分を返すから、続けて `add` を呼べるんだね。RBS は?

**ソラ**: かごを返すから、`Basket`。

```rbs
def add: (String item) -> Basket
```

## 2. 子クラスで困る

**ハル**: ギフト用のかごで、入れてから包んでみよう。

```ruby
GiftBasket.new.add("mug").add("tea").wrap("red")
```

```
Type `::Basket` does not have method `wrap`
```

**ソラ**: え? 動かしたら、ちゃんと包めたよ。

**ハル**: 動くよね。返ってきているのは、本当は `GiftBasket` だから。
でも RBS には、「`add` は `Basket` を返す」と書いてある。

**ソラ**: Steep から見ると、`add` を通ったとたんに、ふつうのかごに戻っちゃうんだ。

**ハル**: では、こう書く。

```rbs
def add: (String item) -> self
```

**ハル**: RBS の `self` は、「呼んだ相手と同じ型」。ふつうのかごの `add` は `Basket` を返して、ギフト用のかごの `add` は `GiftBasket` を返す、という意味になる。

**ソラ**: エラーが消えた!

::: big
呼んだ相手と同じ型
:::

## 3. うそは見つかる

**ソラ**: `add` が、新しいかごを返すとしたら? `self` の代わりに、`Basket.new` で終わるとか。

**ハル**: 試してみよう。

```
lib/basket.rb:7:6: [error]
Cannot allow method body have type
`::Basket` because declared as
type `self`
```

**ソラ**: `Basket.new` も、かごなのに?

**ハル**: ギフト用のかごで、`add` を呼んだときを考えてみて。

**ソラ**: ……あ。`GiftBasket` を返すはずなのに、ふつうのかごが返ってくる。

**ハル**: だから、`self` とは言えない。その場合は、正直に `-> Basket` と書く。

::: unpin
:::

::: note
`self` は、メソッドを呼ぶ相手の型。`Basket.build` のようなクラスのメソッドでは、相手は `Basket` というクラスそのものになる。「そのクラスで作ったもの」を返すときは、`instance` と書く。
:::

**ハル**: もう 1 つ。`dup` の RBS を見て。

```rbs
def dup: () -> self
```

**ソラ**: `dup` は、コピーを作るメソッドだよね。自分そのものは返さないのに、`self`?

**ハル**: RBS の `self` は、型の話。「同じもの」ではなくて「同じ型のもの」。コピーも同じ型だから、これでいい。

## 4. 全部読める

**ハル**: ここで腕試し。`tap` の RBS を読んでみて。

```rbs
def tap: () { (self) -> void } -> self
```

**ソラ**: 引数はなくて、ブロックを受け取る。ブロックに渡ってくるのは、呼んだ相手と同じ型。
ブロックの返り値は使わない。`tap` が返すのも、呼んだ相手と同じ型。

**ハル**: +👏

**ソラ**: だから、途中にはさんで中をのぞけるんだ。

```ruby
[1, 2].tap { |list| puts list.size }.push(3)
```

**ハル**: 返り値を書くときは、こう考えるといい。

| 呼んだ人にしてほしいこと | 書き方 |
| --- | --- |
| 同じ型のものとして使い続ける | `self` |
| 返り値を使わない | `void` |
| 決まったクラスのものを受け取る | そのクラスの名前 |

::: summary ソラのまとめ
- `self` は、「呼んだ相手と同じ型」。相手が子クラスなら、子クラスの型になる。
- クラスの名前を書くと、子クラスだけのメソッドを続けて呼べなくなる。
- 同じものとは限らない。`dup` のコピーも `self`。
:::

**ソラ**: もっと細かく書ける型もある?

**ハル**: 配列の何番目に何が入るか、まで書ける。[次の話](tuples-and-records.md) でどうぞ。
