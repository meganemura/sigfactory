---
title: "しくみ 第9話: 引数に必要なもの"
---

::: summary この話の内容
メソッドの引数は、だれが何を渡すかわからないと、型が決まらない。そこで「何の型か」ではなく「何が必要か」を書く。まだ実験中の機能の話。
:::

## 1. 引数だけ残った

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

**ソラ**: 返り値は `String` と書いてくれた。でも、`person` は `untyped` のまま。`Customer` を渡すつもりなのに。

**ハル**: そのつもりは、コードのどこかに書いてある?

**ソラ**: ……書いてない。

**ハル**: `greeting` は、どこからでも呼べるメソッド。これから書くコードが、別のものを渡すかもしれない。

**ソラ**: 名前が `person` だから、人でしょ?

**ハル**: 名前から決めるのは、推測。sigfactory はしない。

::: note
`private` なメソッドは別。呼んでいるところを全部見つけられたときは、渡している値から引数の型を書く。
:::

## 2. 何が必要かはわかる

**ハル**: では、質問を変えよう。`greeting` は、`person` に何をする?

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

**ハル**: もう 1 つのスイッチも入れて、sigfactory が書いた RBS だよ。そのスイッチは、最後に話すね。
`_Needs_name` の前の `::Sigfactory::` など、話に関係のないところは省いた。

**ハル**: `interface` は、「このメソッドを持っているもの」という型。クラスが何かは問わない。
`(?)` は、「引数は何でもいい」。

**ソラ**: 「`name` を持っているものを、渡してください」。

**ハル**: :ok:

::: big
必要なものだけ書く
:::

**ハル**: 自分の手で `interface` を書く話は、[発展編 3](interfaces.md) にあるよ。

## 3. これで見つかるもの

**ソラ**: 注文から手紙を作るところで、うっかり注文を渡しちゃった。

```ruby
# app/services/note_desk.rb
# の 3 行めと 4 行め
order = Order.find(1)
ThankYouNote.new.greeting(order)
```

**ソラ**: `check` すると、こうなった。

```
app/services/note_desk.rb:4:30: [error]
Cannot pass a value of type `::Order`
as an argument of type
`::Sigfactory::_Needs_name`
```

**ソラ**: `Order` は `name` を持っていない。渡すのは `order.customer` だった!

**ハル**: `person` が `untyped` のときは、注文を渡しているところでは、何も言われなかったよね。

**ソラ**: じゃあ、`person` は `Customer` だって、もうわかったの?

**ハル**: いいや。わかったのは「`name` が必要」だけ。`name` が何を返すかも、わからないままだよ。

**ハル**: だから、その先は調べられない。`person.name.upcsae` と打ち間違えても、間違いだとは言えないんだ。

**ソラ**: クラスまでわかるほうが、ずっと強いんだ。

**ハル**: +👍

## 4. 消えることもある

**ソラ**: `order.customer` を渡すように直したら、`person` が `untyped` に戻っちゃった。

```ruby
order = Order.find(1)
ThankYouNote.new.greeting(order.customer)
```

**ハル**: 第5話を思い出して。`order.customer` は?

**ソラ**: `nil` かもしれない。

**ハル**: `nil` なら落ちるし、`Customer` なら動く。動くかもしれない呼び出しを、間違いとは言えない。
だから sigfactory は、`interface` のほうを引っこめる。

**ソラ**: 第5話では、`nil` かもしれないだけで、間違いと言われたよ。

**ハル**: あれは、ソラが `Order` と書いた型から出た指摘。
この `interface` は、sigfactory が足したもの。だから、必ず落ちる呼び出しだけを間違いと言う。

**ソラ**: すると、注文を渡しても、また何も言われないんだよね。

**ハル**: そう。そこは弱いところ。
`nil` のときにどうするかをコードに書くと、戻ってくるよ。

```ruby
def greeting(person)
  name = person&.name || "friend"
  "Dear #{name},"
end
```

```rbs
def greeting: (_Needs_name? person) -> ::String
```

**ソラ**: `?` がついた。「`name` を持っているものか、`nil` を渡してください」。

**ハル**: :nod:

**ハル**: `nil` のことは別に考えて、`?` で表す。`nil` でなければ、`name` を必ず呼ぶからね。

::: note
`"Ann"` のような、アプリのクラスではない値を渡しているときも、引っこめることがある。`String` にはほかの gem もメソッドを足せるので、必ず落ちるとは言えないから。
:::

**ハル**: メソッドの中身を読んで、はじめから `interface` を書かないこともある。

```ruby
def greeting(person, long)
  return "Hi," unless long
  "Dear #{person.name},"
end
```

**ソラ**: `long` が `false` なら、`name` を呼ばない。`name` のないものを渡しても、落ちないことがある。

::: big accent
必ず呼ぶときだけ
:::

::: unpin
:::

## 5. 分けて数える

**ソラ**: これで、型がついた割合も上がるね。

**ハル**: 上がらないよ。`sigfactory stats` は、別の行に数える。Shop アプリ全体では、こう。

```
interface only: 4 calls on a value
known by the methods it needs,
not counted as typed
```

**ソラ**: 「必要なメソッドだけがわかっている値の、呼び出しが 4 つ。型がついたとは数えない」。
……まぜると、よく見えすぎるからだ。

**ハル**: そう。「`Customer` だ」と「`name` が必要」では、言えることの大きさが違うからね。

**ハル**: この機能は、まだ実験中。なくても動くメソッドまで「必要」と書いてしまうコードが見つかって、直すこともある。
初期設定ではオフで、`infer_types` をオンにして、コマンドの前にこう書いたときだけ動く。

```
$ SIGFACTORY_INTERFACES=1 \
    bundle exec sigfactory check
```

**ハル**: `rbs` にも `stats` にも、同じように書く。書かずに動かすと、`interface` は消えるよ。

::: summary ソラのまとめ
- どこからでも呼べるメソッドの引数は、何のクラスか決められない。
- そこで「何が必要か」を、RBS の `interface` で書く。書くのは、必ず呼ぶメソッドだけ。
- 動くかもしれない呼び出しまで止めてしまうなら、引っこめて `untyped` に戻す。
- クラスまでわかった型とは、分けて数える。まだ実験中で、初期設定ではオフ。
:::

**ソラ**: 「必ず呼ぶ」の見分け方に穴がないかは、どうやって確かめるの?

**ハル**: 今は、テストで試している。でも、例はいくつ集めても「試したもの」だけ。「もう穴はない」とは言えない。

**ハル**: 「全部」について言うには、別の道具がいる。[次の話](test-and-proof.md) で、証明をゼロから話すよ。
