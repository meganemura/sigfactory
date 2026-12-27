---
title: "RBS 第3話: RBS を読んでみる"
---

::: summary この話の内容
RBS でよく見る書き方を、買いものかごのクラスで読んでみる。`?` と `untyped` がわかれば、この先の話はもう読める。
:::

## 1. 1 行ずつ読む

**ハル**: 買いものかごの RBS だよ。読んでみて。

::: pin
```rbs
class Basket
  attr_reader items: Array[Item]
  attr_reader note: String?
  attr_reader status: "pending" | "paid"

  def initialize: () -> void
  def empty?: () -> bool
  def add: (Item item, ?Integer count) -> void
  def extra: () -> untyped
end
```
:::

**ソラ**: `empty?` は、何も受け取らなくて、`bool` を返す。

**ハル**: +👍

**ソラ**: `items` の `Array[Item]` は……`Item` が入った配列?

**ハル**: 正解。かっこの中は、入っているものの型。

**ソラ**: `status` の縦線は?

**ハル**: 「または」と読む。`"pending"` か `"paid"` の、どちらかの文字列。
`Integer | String` のように、型と型を並べることもできる。

**ソラ**: `add` の `?Integer` は、「整数かも」?

**ハル**: 惜しい。前につく `?` は、「渡さなくてもいい引数」の印。
`void` は、「返り値は使わないでね」という意味だよ。

**ソラ**: `note` は、うしろに `?` がついてる。

**ハル**: それがいちばん大事な記号。次で見よう。

::: unpin
:::

## 2. うしろの ? は nil かも

**ハル**: `String?` は、「文字列か、`nil`」。`String | nil` を短く書いたもの。

**ソラ**: 注文につけるメモは、書かない人もいるからね。

**ハル**: では、メモを大文字にするこのコードは?

```ruby
basket = Basket.new
basket.note.upcase
```

**ソラ**: メモがないと、`nil.upcase` になって……落ちる!

```
lib/gift.rb:2:12: [error]
Type `(::String | nil)` does not have
method `upcase`
```

**ソラ**: Steep も、同じことを言ってる。「文字列か `nil`、という型に `upcase` はない」。

**ハル**: 直し方は 2 つ。どちらも、`nil` のときのことを書いているね。

```ruby
basket.note&.upcase

note = basket.note
note.upcase if note
```

**ハル**: Steep は `if note` を読んで、「この中では `nil` ではない」とわかってくれる。

## 3. untyped はわからない

**ソラ**: さいごの `untyped` は?

**ハル**: 「型がわからない」という印。何が返ってくるか、だれも言っていない。

**ソラ**: じゃあ、`basket.extra.nmae` と打ち間違えたら?

**ハル**: Steep は何も言わない。どんな値かわからないから、間違いだとも言えないんだ。

**ソラ**: `untyped` のところは、だれも見ていないんだね。

**ハル**: そう。しかも、`untyped` から取り出した値も `untyped` になる。そこから先も、だれも見ていない。

**ソラ**: TypeScript で見たことがあるよ。`?` は省略できるってこと？

**ハル**: 引数の型の前なら、省略できるって意味だよ。`String?` みたいに型の後ろに付くと、TypeScript でいう `string | null` に近いんだ。

**ソラ**: じゃあ、さっきの `untyped` は `any` みたいなもの？

**ハル**: うん。型を別のファイルに書くところは、TypeScript の `.d.ts` に似ているね。

**ハル**: `untyped` は便利だけど、増えるほど、見つかる間違いは減る。これはずっと出てくる話だよ。

## 4. だれが書く?

**ソラ**: RBS、読めるようになった気がする。自分の Rails アプリにも書いてみようかな。

**ハル**: `Customer` のテーブルに、`name` というカラムが 1 つあるとする。
そのために RBS に書くメソッドは、いくつだと思う?

**ソラ**: 読む `name` と、書く `name=`。2 つ?

**ハル**: Rails がたくさん用意するんだ。sigfactory が書く RBS では、20 個。

```rbs
def name: () -> String
def name=: (String) -> String
def name_changed?: (?from: String?, ?to: String?) -> bool
def name_was: () -> String?
```

**ハル**: これは、その一部だよ。保存する前に変わったか、変わる前は何だったか、などを聞くメソッド。

**ソラ**: カラム 1 つで 20 個……。カラムを足すたびに、書くの?

**ハル**: 人が書くと、書き忘れや、古いままの RBS が必ず出てくる。

**ハル**: だから、機械が知っていることは機械に書いてもらう。それが sigfactory。

::: summary 読み方の表
| 書き方 | 読み方 |
| --- | --- |
| `(A) -> B` | `A` を受け取って、`B` を返す |
| `A?` | `A` か `nil`(うしろにつく `?`) |
| `A \| B` | `A` か `B` |
| `Array[A]` | `A` が入った配列 |
| `?A` | 渡さなくてもいい引数(前につく `?`) |
| `void` | 返り値は使わない |
| `untyped` | わからない。調べない |
:::

**ソラ**: :ok:

**ハル**: RBS には、もっといろいろな書き方がある。それは [RBS 基礎編](rbs-first.md) にまとめたから、あとで読めば大丈夫。

**ハル**: では、[次の話](your-app.md) で、自分のアプリに入れてみよう。
