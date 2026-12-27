---
title: "RBS 発展編 3: クラスを決めない型"
---

::: summary この話の内容
「`Customer` を渡して」ではなくて、「`name` を持っているものを渡して」と書く方法。RBS の `interface` の話。
:::

## 1. どちらにもお礼を

**ソラ**: お礼の文に相手の名前を入れたいんだ。お客さん(`Customer`)にも、マグカップの仕入れ先(`Supplier`)にも使えるように、どちらも `person` で受け取るよ。

::: pin
```ruby
# lib/thanks.rb
class Thanks
  def to(person)
    "Thank you, #{person.name}!"
  end
end

thanks = Thanks.new
thanks.to(Customer.new)
thanks.to(Supplier.new)
```
:::

**ソラ**: RBS は `def to: (Customer person) -> String` にした。そうしたら、`Supplier` のほうでエラーになった。

```
lib/thanks.rb:10:10: [error]
Cannot pass a value of type `::Supplier`
as an argument of type `::Customer`
```

**ハル**: `Customer | Supplier` と書けば通るよ。

**ソラ**: でも、来月スタッフにも送りたくなったら、また書き足すんだよね。`untyped` なら?

**ハル**: 何でも通る。`name` のない `Order` を渡しても、通ってしまう。

**ソラ**: ちょうどいいのがほしい。

**ソラ**: :think:

## 2. 何が必要かを書く

**ハル**: `to` は、`person` に何をしている?

**ソラ**: `name` を呼ぶだけ。

**ハル**: では、それをそのまま型にしよう。

```rbs
interface _Named
  def name: () -> String
end

class Thanks
  def to: (_Named person) -> String
end
```

**ハル**: `interface` は、「このメソッドを持っているもの」という型。名前は `_` で始める決まりだよ。

**ソラ**: 「文字列を返す `name` を持っているものを、渡してください」。……`Customer` も `Supplier` も通った!

**ソラ**: `Customer` のほうに、「`_Named` です」って書かなくていいの?

**ハル**: いらない。`Customer` の RBS に、文字列を返す `name` があれば、それだけで通る。

**ソラ**: Ruby の、ダックタイピングみたい。

**ハル**: 同じ考え方だよ。アヒルのように鳴くなら、アヒルとして扱う。クラスの名前は聞かない。
`interface` は、その「鳴く」を型に書いたもの。

## 3. 両側で見つかる

**ハル**: `Order` を渡してみよう。`Order` に `name` はない。

```
Cannot pass a value of type `::Order`
as an argument of type `::_Named`
```

**ソラ**: ちゃんと止まる。

**ハル**: では、ゲスト。`name` はあるけど、RBS では `() -> String?`。

```
Cannot pass a value of type `::Guest`
as an argument of type `::_Named`
  ::Guest <: ::_Named
    () -> (::String | nil) <: () -> ::String
      (::String | nil) <: ::String
        nil <: ::String
```

**ハル**: `<:` は、「左のものを、右の場所に入れられる」と読む。ここに出ているのは、どれも成り立たなかったもの。

**ソラ**: いちばん下は、「`nil` は `String` の場所に入らない」。
……そうか、名前のないゲストだと「Thank you, !」になっちゃう。

**ハル**: メソッドがあるかだけでなく、何を返すかも見てくれるんだ。

**ハル**: メソッドの中も見てくれる。`to` の中で `person.email` を呼ぶと?

```
Type `::_Named` does not have
method `email`
```

**ソラ**: 「必要なのは `name` だけ」って書いたのに、ほかのものも使ったから。

**ハル**: +👍

::: unpin
:::

**ハル**: 同じ理由で、`_Named` の値には `nil?` や `is_a?` も呼べない。どちらも `_Named` に書いていないメソッドだから。

## 4. もう使っている

**ハル**: じつは、ソラは毎日 `interface` を使っている。`puts` の RBS はこう(`self?.` の印は、ここでも省いた)。

```rbs
def puts: (*_ToS objects) -> nil

interface _ToS
  def to_s: () -> String
end
```

**ソラ**: `*` は、いくつでも、の印だよね。`puts` は、`to_s` を持っているものなら、何でもいくつでも受け取る。

**ハル**: 読めたね。`puts` は、文字にするために `to_s` を呼ぶ。だから「`to_s` が必要」と書いてある。

**ソラ**: じゃあ、引数は全部 `interface` にしたほうがいい?

**ハル**: いつもではない。`Customer` と書けば、`name` のほかのメソッドも全部使える。
決まったクラスだけを受け取るなら、クラスの名前。いろいろなクラスを受け取るなら、`interface`。

**ハル**: sigfactory も、引数の `interface` を書くことがあるよ。[第9話（引数に必要な型）](what-it-needs.md) で見たね。

::: summary ソラのまとめ
- `interface` は、「このメソッドを持っているもの」という型。クラスの側に、`interface` の名前は書かなくていい。
- 渡すところでは、メソッドがないものや、返す型が合わないものが見つかる。
- メソッドの中では、`interface` に書いていないメソッドを呼ぶと見つかる。
:::

**ソラ**: 引数はわかった。返り値にも、クラスの名前ではない書き方はある?

**ハル**: ある。[次の話](self.md) の `self` がそう。
