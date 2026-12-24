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

**ハル**: 自分の手で `interface` を書く話は、[RBS 発展編 3](interfaces.md) にあるよ。

## 3. これで見つかるもの

**ソラ**: `Order` から手紙を作るところで、うっかり `Order` を渡しちゃった。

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

**ハル**: `person` が `untyped` のときは、`Order` を渡しているところでは、何も言われなかったよね。

**ソラ**: じゃあ、`person` は `Customer` だって、もうわかったの?

**ハル**: いいや。わかったのは「`name` が必要」だけ。`name` が何を返すかも、わからないままだよ。

**ハル**: だから、その先は調べられない。`person.name.upcsae` と打ち間違えても、間違いだとは言えないんだ。

**ソラ**: クラスまでわかるほうが、ずっと強いんだ。

**ハル**: +👍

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
    (untyped person,
     (false | nil) long) -> ::String
  | (_Needs_name person,
     untyped long) -> ::String
```

**ソラ**: `|` の前と後ろで、2 つある。

**ハル**: 呼び方ごとに 1 つずつだね。これを **オーバーロード(overload)** という。
呼び出しに合うものを、上から順に探すよ。

**ソラ**: 上は、「`long` が `false` か `nil` なら、`person` は何でもいい」。
下は、「そうでなければ、`name` がいる」。

::: note
`?` がついた RBS にも、じつは `|` の行がもう 1 つある。メソッドの中身を調べるためだけの行で、ブロックなしの呼び出しには合わない。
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

## 6. 分けて数える

**ソラ**: これで、型がついた割合も上がるね。

**ハル**: 上がらないよ。`sigfactory stats` は、別の行に数える。Shop アプリ全体では、こう。

```
interface only: 8 calls on a value
known by the methods it needs,
not counted as typed
```

**ソラ**: 「必要なメソッドだけがわかっている値の、呼び出しが 8 つ。型がついたとは数えない」。
……まぜると、よく見えすぎるからだ。

**ハル**: そう。「`Customer` だ」と「`name` が必要」では、言えることの大きさが違うからね。

**ソラ**: `name` を呼ばずに、`"Dear #{person},"` と書いたら?

**ハル**: 文字列にするには `to_s` があればいい。ふつうのオブジェクトなら、どれも持っている。だから、`person` は `untyped` のまま。

**ハル**: ただ、「わからない」のではなくて、「何でもいい」とわかっている。`sigfactory rbs` は、これも分けて数えるよ。

```
gave 5 parameters an interface
of what the body needs;
3 more take any value
```

**ソラ**: 「`interface` がついた引数が 5 つ。ほかに、何でもいい引数が 3 つ」。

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
- `true` か `false` の引数で必要なものが変わるときは、呼び方ごとに分けて書く。
- 間違いと言うのは、必ず落ちる呼び出しだけ。`nil` かもしれない値は通すので、そこも見つけたいなら、自分で型を書く。
- クラスまでわかった型とは、分けて数える。まだ実験中で、初期設定ではオフ。
:::

**ソラ**: 「必ず呼ぶ」の見分け方に穴がないかは、どうやって確かめるの?

**ハル**: 今は、テストで試している。でも、例はいくつ集めても「試したもの」だけ。「もう穴はない」とは言えない。

**ハル**: 「全部」について言うには、別のツールがいる。[次の話](test-and-proof.md) で、証明をゼロから話すよ。
