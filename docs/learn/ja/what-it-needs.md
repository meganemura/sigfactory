---
title: "しくみ 第9話: 引数に必要なもの"
---

::: summary この話の内容
メソッドの引数の型は、呼び出しから分かることがあるよ。クラスが分からなくても、必要なメソッドが本体から分かることもあるんだ。
:::

## 1. 呼び出しを集める

**ソラ**: お礼の手紙に宛名を入れたいんだ。自分で書いたメソッドの型を推論してもらうために、`config/sigfactory.rb` で `Sigfactory.infer_types = true` にしたよ。

::: pin
```ruby
class ThankYouNote
  def greeting(person)
    "Dear #{person.name},"
  end
end
```
:::

**ソラ**: 呼んでいるのは 1 か所だけ。お客さんを表すクラスが `Customer` で、そこから 1 人探して渡してるよ。

**ハル**: クラスは `app/services/thank_you_note.rb` に保存しよう。呼び出しは下の `run` の中に書くよ。行番号をそろえるため、ファイル名のコメントは省いてね。

```ruby
# app/services/note_desk.rb
class NoteDesk
  def run
    ThankYouNote.new.greeting(Customer.find(1))
  end
end
```

**ハル**: 今回の Shop アプリでは呼び出しをたどれるよ。生成された型から、ブロックを受け取る部分を省いたよ。

```rbs
def greeting: (::Customer person) -> ::String
```

**ソラ**: `::Customer person` って、名前が二つ並んでる?

**ハル**: 先に型、次に引数の名前だよ。`Customer.find(1)` で見つけたお客さんを、`greeting` の中では `person` と呼んでるんだ。

**ソラ**: じゃあ、間違えてお客さんの代わりに注文そのものを渡すと?

```ruby
order = Order.find(1)
ThankYouNote.new.greeting(order)
```

**ハル**: 最初の呼び出しをこの二行に替えてみよう。ここからは `sigfactory check` の指摘を一つずつ抜き出して、途中で改行したよ。

```
app/services/thank_you_note.rb:3:19: [error]
Type `::Order` does not have method `name`
```

**ソラ**: メソッドの中でエラーが出た!

**ハル**: 今度は、呼び出しから `person` が `Order` だと分かる。`name` を呼べないことが本体の方で分かったね。

::: unpin
:::

## 2. 二つの呼び出し

**ソラ**: 注文が `order` で、その注文をしたお客さんが `order.customer` だね。両方を順番に `greeting` に渡したらどうなる?

```ruby
order = Order.find(1)
ThankYouNote.new.greeting(order.customer)
ThankYouNote.new.greeting(order)
```

```
app/services/thank_you_note.rb:3:19: [error]
Type `(::Customer | ::Order | nil)`
does not have method `name`
```

**ハル**: 二つの呼び出しから、型の候補が増えたね。お客さんがいない場合もある。そんなときに店としてどうするか、呼ぶ前に決めておこう。

**ソラ**: 呼び出すところで検査したいときは?

**ハル**: お客さんが必ず必要なら、その型を `sig/thank_you_note.rbs` に書こう。これが宣言した型(promised type)だよ。

```rbs
class ThankYouNote
  def greeting: (Customer person) -> String
end
```

**ソラ**: 今度は呼び出しの方に指摘が出た。お客さんを渡す行でも `nil` かどうか確かめる必要があるんだね。

```
app/services/note_desk.rb:4:30: [error]
Cannot pass a value of type
`(::Customer | nil)` as an argument
of type `::Customer`
```

## 3. クラスが分からないとき

**ソラ**: 呼び出しが全部見つからなかったら?

**ハル**: 本体から必要なものが分かることがあるよ。ここでは必ず `name` を呼ぶ。必要なメソッドを並べた型、インターフェース(interface)で表せるね。

```rbs
interface _Needs_name
  def name: (?) -> untyped
end
```

**ハル**: これは簡単にした例だよ。`(?)` は引数を決めていない。戻り値の型も分からない。使い方は [RBS 基礎編のインターフェース](interfaces.md) で見よう。

**ソラ**: 長いあいさつのときだけ `name` を呼んだら?

**ハル**: どちらにするかが引数で決まれば、sigfactory は呼び方ごとに型を書き分けられることがあるよ。オーバーロード(overload)という。一方は何でも受け取り(`top`)、もう一方は `name` を求めるんだ。

## 4. 渡した先でわかる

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

**ソラ**: この `customer` は、さっきの `person` と同じもの?

**ハル**: 同じお客さんを渡すことはできるよ。手紙を書く `greeting` では `person`、注文する `place` では `customer` って名前で受け取ってるんだ。

**ソラ**: じゃあ、`customer: customer` って、どうして二つあるの?

**ハル**: 右が `place` で受け取ったお客さん。左の `customer:` は、その人を「この注文をしたお客さん」として登録するためのキーだよ。`Order` に `belongs_to :customer` と書いてあるんだ。
`Coupon` のような別のものを入れると?

**ソラ**: Rails が例外を出す。

**ハル**: だから、だれも呼んでいなくても、クラスまで書ける。

```rbs
def place:
    (::Customer? customer) -> …
```

**ソラ**: `interface` じゃなくて、`Customer` か `nil` だね。`Coupon` を渡したときの指摘を見てみよう。

```
app/services/till.rb:3:21: [error]
Cannot pass `Coupon` as `customer`:
`Basket#place` needs a value
of class `Customer`
```

**ハル**: 渡した先を見る決まりは、もう 1 つある。
`Customer.create!(name: name)` に渡すだけの `name` なら、まだ呼び出しがないときに `create!` が受け取る型と同じ `String` と書けることがあるよ。

::: unpin
:::

**ハル**: どうしてそう言っていいのかは、[契約の証明](prove-a-contract.md) と [渡すだけの引数](pass-it-on.md) で、模型(model)についての証明を見よう。

::: summary ソラのまとめ
- 呼び出しからクラスが分かると、メソッドの中で間違いが見つかることもある。
- `interface` で必要なメソッドを表せる。渡した先から型が分かることもある。
- どれも `infer_types` の機能で、初期設定ではオフ。
:::

**ソラ**: 「必ず呼ぶ」の見分け方に穴がないかは、どうやって確かめるの?

**ハル**: 今は、テストで試している。でも、例はいくつ集めても「試したもの」だけ。「もう穴はない」とは言えない。

**ハル**: 「全部」について言うには、別のツールがいる。[次の話](test-and-proof.md) で、証明をゼロから話すよ。
