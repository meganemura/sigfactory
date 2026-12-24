---
title: "しくみ 第9話: 引数に必要なもの"
---

::: summary この話の内容
メソッドの引数の型は、だれが何を渡すかで決まる。渡す人を全部見つけられないときは、「何の型か」ではなく「何が必要か」を書く。
:::

## 1. 呼び出しを集める

**ソラ**: お礼の手紙を作るクラスを書いたよ。第8話のスイッチ(`infer_types`)もオンにした。

::: pin
```ruby
class ThankYouNote
  def greeting(person)
    "Dear #{person.name},"
  end
end
```
:::

**ソラ**: 呼んでいるのは 1 か所だけ。`Customer` を渡している。

```ruby
# app/services/note_desk.rb
ThankYouNote.new
  .greeting(Customer.find(1))
```

**ソラ**: できた RBS では、返り値は `String`。でも `person` には、知らない型がついている。

```rbs
def greeting:
    (_Needs_name person) -> ::String
```

**ソラ**: `Customer` しか渡していないのに、どうして `Customer` じゃないの?

**ハル**: `_Needs_name` の話は、第 2 節でするね。先に、`Customer` にならなかった理由から。

**ハル**: 引数の型を決めるとき、sigfactory はまず、そのメソッドの呼び出しを集める。
アプリの中の呼び出しを全部見つけられたら、渡している値の型を書く。

**ソラ**: 全部って、1 か所だよ?

**ハル**: アプリの中ではね。でも、使っている gem の中は?
`sigfactory untyped` で、クラスにならなかった理由がわかるよ。

```
ThankYouNote parameter person of
method greeting has an interface
alone, ::Sigfactory::_Needs_name,
since its class is not known:
net-imap lib/net/imap.rb:1005
may call greeting
```

**ソラ**: 「クラスはわからない。net-imap が `greeting` を呼ぶかもしれない」。……メールの gem だよね? わたしのクラスは知らないはずだよ。

**ハル**: たぶんね。でも、その gem のコードにも `greeting` という名前が出てくる。
「たぶん」では、クラスを書かない。

**ソラ**: じゃあ、だれも使っていない名前なら?

**ハル**: メソッドの名前を `for_customer` に変えると、こうなる。

```rbs
def for_customer:
    (::Customer person) -> ::String
```

**ソラ**: `Customer` になった!

::: note
これは Rails アプリの話。gem を作っているときは、使う人のコードが見えないので、`public` なメソッドの引数は `untyped` のまま。
アプリでも、1 つ前提(premise)がある。「gem が、メソッドの名前を文字列の部品から組み立てて呼ぶことはない」。`sigfactory assumed` に出てくる。
:::

## 2. 何が必要かはわかる

**ハル**: `greeting` に戻ろう。だれが呼ぶか、言い切れない。そんなときは、質問を変える。

**ハル**: `greeting` は、`person` に何をする?

**ソラ**: `name` を呼ぶ。

**ハル**: いつも?

**ソラ**: いつも。`if` も何もないから。

**ハル**: つまり、`name` がないものを渡すと、必ず落ちる。それなら、型として書ける。

```rbs
interface _Needs_name
  def name: (?) -> untyped
end

class ::ThankYouNote
  def greeting: (_Needs_name person) -> ::String
end
```

**ハル**: これが、さっきの `_Needs_name` の中身。sigfactory が書いた RBS だよ。
`_Needs_name` の前の `::Sigfactory::` など、話に関係のないところは省いた。

**ハル**: `interface` は、「このメソッドを持っているもの」という型。クラスが何かは問わない。
`(?)` は、「引数は何でもいい」。

**ソラ**: 「`name` を持っているものを、渡してください」。

**ハル**: :ok:

::: big
必要なものだけ書く
:::

**ハル**: 自分の手で `interface` を書く話は、[RBS 発展編 3](interfaces.md) にあるよ。

## 3. これで見つかるもの

**ソラ**: `Order` から手紙を作るように変えたら、うっかり `Order` を渡しちゃった。

```ruby
# app/services/note_desk.rb
# の 3 行目と 4 行目
order = Order.find(1)
ThankYouNote.new.greeting(order)
```

**ソラ**: `check` すると、こうなった。

```
app/services/note_desk.rb:4:30: [error]
Cannot pass `Order` as `person`:
`ThankYouNote#greeting` needs
a value that answers `name`
```

**ソラ**: 「`greeting` には、`name` メソッドを持つ値が必要」。でも、`Order` は `name` を持っていない。渡すのは `order.customer` だった!

**ハル**: もし `person` が `untyped` だったら、`Order` を渡しても、何も言われない。

**ソラ**: じゃあ、`person` は `Customer` だって、もうわかったの?

**ハル**: いいや。わかったのは「`name` が必要」だけ。`name` が何を返すかも、わからないままだよ。

**ハル**: だから、その先は調べられない。`person.name.upcsae` と打ち間違えても、間違いだとは言えないんだ。

**ソラ**: クラスまでわかるほうが、ずっと強いんだ。

**ハル**: +👍

::: note
クラスまでわかるときは、指摘の出る場所が変わる。`for_customer` に `Order` を渡すと、`person.name` の行に「`::Order` には `name` がない」と出る。どの呼び出しが `Order` を渡したかは、まだ教えてくれない。
:::

## 4. nil かもしれないとき

**ソラ**: `Customer` を渡す行を、前に足したよ。`Order` の行は、試しに残してある。

```ruby
# app/services/note_desk.rb
# の 3 行目から 5 行目
order = Order.find(1)
ThankYouNote.new.greeting(order.customer)
ThankYouNote.new.greeting(order)
```

**ソラ**: 間違いと言われたのは、5 行目の `Order` だけ。でも、RBS に `?` がついた。

```rbs
def greeting:
    (_Needs_name? person) -> ::String
```

**ハル**: 第5話を思い出して。`order.customer` は?

**ソラ**: `nil` かもしれない。

**ハル**: `nil` なら落ちるし、`Customer` なら動く。動くかもしれない呼び出しを、間違いとは言えない。
だから sigfactory は、`?` をつけて `nil` も通す。

**ソラ**: 「`nil` を渡しても大丈夫」という意味ではないんだね。

**ハル**: そう。`Customer` が消えた `Order` だと、4 行目は落ちる。それでも `check` は何も言わない。そこは弱いところ。

**ソラ**: 第5話では、`nil` かもしれないだけで、間違いと言われたよ。

**ハル**: あれは、ソラが `Order` と書いた型から出た指摘。
この `interface` は、sigfactory が足したもの。だから、必ず落ちる呼び出しだけを間違いと言う。

**ソラ**: じゃあ、ここでも自分で型を書けばいい?

```rbs
# sig/thank_you_note.rbs
class ThankYouNote
  def greeting:
    (Customer person) -> String
end
```

**ハル**: うん。今度は、4 行目も見つかる。

```
app/services/note_desk.rb:4:30: [error]
Cannot pass a value of type
`(::Customer | nil)` as an argument
of type `::Customer`
```

**ハル**: もう 1 つの手は、`nil` のときにどうするかを、コードに書くこと。

```ruby
def greeting(person)
  name = person&.name || "friend"
  "Dear #{name},"
end
```

**ソラ**: これなら、`nil` を渡しても落ちない。

**ハル**: :nod:

::: note
`interface` が消えて、`untyped` に戻ることもある。たとえば、`"Ann"` のような文字列を渡しているところがあるとき。`String` にはほかの gem もメソッドを足せるので、必ず落ちるとは言えないから。
:::

::: unpin
:::

## 5. 呼び方で分ける

**ソラ**: 短い手紙も作れるようにしたよ。

```ruby
def greeting(person, long)
  return "Hi," unless long
  "Dear #{person.name},"
end
```

**ハル**: `name` を必ず呼ぶ?

**ソラ**: `long` が `false` なら呼ばない。じゃあ、「必要」とは書けないね。

**ハル**: 1 つにまとめると書けない。でも、必要かどうかは `long` だけで決まる。
だから、呼び方で分けて書く。

```rbs
def greeting:
    (top person,
     (false | nil) long) -> ::String
  | (_Needs_name person,
     top long) -> ::String
```

**ソラ**: `|` の前と後ろで、2 つある。

**ハル**: 呼び方ごとに 1 つずつだね。これを **オーバーロード(overload)** という。
呼び出しに合うものを、上から順に探すよ。

**ソラ**: `top` って?

**ハル**: 「どんな値でも渡していい」という型([RBS 発展編 1](bot-and-top.md))。

**ソラ**: じゃあ上は、「`long` が `false` か `nil` なら、`person` は何でもいい」。
下は、「そうでなければ、`name` がいる」。

::: note
ここでも、`?` がついた RBS でも、じつは `|` の行がもう 1 つある。メソッドの中身を調べるためだけの行で、ブロックなしの呼び出しには合わない。
:::

**ハル**: `Order` を渡してみよう。

```ruby
# app/services/note_desk.rb
# の 4 行目と 5 行目
ThankYouNote.new.greeting(order, false)
ThankYouNote.new.greeting(order, true)
```

```
app/services/note_desk.rb:5:4: [error]
`ThankYouNote#greeting` takes
no such call: `person` has to be
a value that answers `name`
when `long` is true
```

**ソラ**: 間違いと言われたのは、`true` のほうだけ。ちゃんと分かれてる!

::: big accent
必ず呼ぶときだけ
:::

**ハル**: 分けられるのは、`long` のような引数で決まるときだけ。
「朝の 6 時前なら呼ばない」のように、呼ぶ側から見えないことで決まるなら、`untyped` のままにする。

## 6. 渡した先でわかる

**ソラ**: 渡すだけのメソッドもあるよ。`name` も何も呼んでいない。

::: pin
```ruby
class Basket
  def place(customer)
    Order.create!(customer: customer)
  end
end
```
:::

**ハル**: 渡した先は、`Order` の `customer`。モデルには `belongs_to :customer` と書いてある。
`Coupon` のような別のものを入れると?

**ソラ**: Rails が例外を出す。

**ハル**: だから、だれも呼んでいなくても、クラスまで書ける。

```rbs
def place:
    (::Customer? customer) -> …
```

**ソラ**: `interface` じゃなくて、`Customer` だ!

```
app/services/till.rb:3:21: [error]
Cannot pass `Coupon` as `customer`:
`Basket#place` needs a value
of class `Customer`
```

**ハル**: 渡した先を見る決まりは、もう 1 つある。
`Customer.create!(name: name)` に渡すだけの `name` なら、`create!` が受け取る型と同じ `String` と書くよ。

::: unpin
:::

::: note
どうしてそう言っていいのかは、[Lean 発展編 1](prove-a-contract.md) と [Lean 発展編 4](pass-it-on.md) で証明している。
:::

## 7. 分けて数える

**ソラ**: これで、型がついた引数がたくさん増えるね。

**ハル**: ただし、`interface` は分けて数える。`sigfactory stats` では、別の行。Shop アプリ全体だと、こう。

```
interface only: 8 calls on a value
known by the methods it needs,
not counted as typed
```

**ソラ**: 「必要なメソッドだけがわかっている値の、呼び出しが 8 つ。型がついたとは数えない」。
……まぜると、よく見えすぎるからだ。

**ハル**: そう。「`Customer` だ」と「`name` が必要」では、言えることの大きさが違うからね。

**ソラ**: `name` を呼ばずに、`"Dear #{person},"` と書いたら?

**ハル**: 文字列にするには `to_s` があればいい。だから、こう書く。

```rbs
def greeting:
    (_Needs_to_s person) -> ::String
```

**ソラ**: `to_s` は、ふつうのオブジェクトならどれも持っているよね。`untyped` と同じじゃない?

**ハル**: 渡せるものは、ほとんど同じ。でも `untyped` は「わからない」で、こっちは「何でもいいと、わかった」。
`if` で調べるだけの引数なら、`top` と書くよ。

**ハル**: 「何でもいい」も、型が見つかったわけではない。だから `sigfactory rbs` は、これも分けて数える。(途中を省いたよ。)

```
gave 5 parameters an interface
of what the body needs, …
4 the type of the place it is
handed on to; 6 more take
any value
```

**ソラ**: 「`interface` がついた引数が 5 つ、渡した先の型が 4 つ。ほかに、何でもいい引数が 6 つ」。

**ハル**: この話の型は、どれも `infer_types` をオンにするとつく。初期設定ではオフ。
なくても動くメソッドまで「必要」と書いてしまうコードが見つかって、直すこともある。だから、まだ初期設定ではオンにしていない。

::: summary ソラのまとめ
- アプリの中の呼び出しを全部見つけられた引数には、渡している値の型がつく。
- 見つけられないときは「何が必要か」を、RBS の `interface` で書く。書くのは、必ず呼ぶメソッドだけ。
- 渡すだけの引数は、渡した先から型がわかることがある。
- `true` か `false` の引数で必要なものが変わるときは、呼び方ごとに分けて書く。
- 間違いと言うのは、必ず落ちる呼び出しだけ。`nil` かもしれない値は通すので、そこも見つけたいなら、自分で型を書く。
- `interface` は、クラスまでわかった型とは分けて数える。
- どれも `infer_types` の機能で、初期設定ではオフ。
:::

**ソラ**: 「必ず呼ぶ」の見分け方に穴がないかは、どうやって確かめるの?

**ハル**: 今は、テストで試している。でも、例はいくつ集めても「試したもの」だけ。「もう穴はない」とは言えない。

**ハル**: 「全部」について言うには、別のツールがいる。[次の話](test-and-proof.md) で、証明をゼロから話すよ。
