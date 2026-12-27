---
title: "RBS 発展編 5: 中身の形まで書く"
---

::: summary この話の内容
「1 番目は文字列、2 番目は整数」「`:size` は整数」。配列とハッシュの中身の形まで書く型と、その落とし穴の話。
:::

## 1. 正しいのにエラー

**ソラ**: いちばん売れた商品の、名前と数を返すメソッドを書いたよ。

::: pin
```ruby
# lib/report.rb
class Report
  def best
    ["Mug", 12]
  end
end

name, count = Report.new.best
puts name.upcase
puts count + 1
```
:::

**ソラ**: 文字列と整数が入った配列だから、RBS はこう。

```rbs
def best: () -> Array[String | Integer]
```

```
lib/report.rb:9:10: [error]
Type `(::String | ::Integer | nil)`
does not have method `upcase`
```

**ソラ**: `count + 1` にも、同じようなエラーが出た。

**ソラ**: 動かすと、ちゃんと `MUG` と出るのに。

**ハル**: 書いた型は「文字列か整数が、いくつか入った配列」。どこに何が入るかは、言っていない。

**ソラ**: それで、`name` が整数かもしれないし、空っぽで `nil` かもしれない、になるんだ。

**ハル**: うそではないけど、広すぎる。もっと狭く書こう。

## 2. タプル

**ハル**: 場所ごとに書く。

```rbs
def best: () -> [String, Integer]
```

**ハル**: これが **タプル(tuple)**。「1 番目は文字列、2 番目は整数。それで全部」という配列。

**ソラ**: エラーが消えた! `Array[…]` は「何が入るか」で、`[…, …]` は「どこに何が入るか」なんだね。

**ハル**: 順番を間違えて `[12, "Mug"]` を返すと、それも見つかる。

```
lib/report.rb:3:6: [error]
Cannot allow method body have type
`[::Integer, ::String]` because declared
as type `[::String, ::Integer]`
```

**ハル**: `["Mug", 12]` を一度変数に入れてから返すと、Steep は広いほうの `Array[String | Integer]` と読んで、エラーにする。そのまま返せば通る。

## 3. レコード

**ハル**: ハッシュにも、同じ考えの型がある。**レコード(record)** という。Rails でいうレコード、テーブルの 1 行とは別のものだよ。

```rbs
def spec: () -> { color: String, size: Integer }
```

**ソラ**: 「`:color` は文字列、`:size` は整数」。そのまま読める。

**ハル**: レコードを使わないなら、`Hash[キーの型, 値の型]` と書く。
でも `Hash[Symbol, String | Integer]` だと、`spec[:size] + 1` はエラー。文字列かもしれないからね。レコードなら通る。

**ハル**: 書き忘れも見つかる。`{ color: "red" }` だけを返すと?

```
Cannot allow method body have type
`{ :color => ::String }` because declared
as type `{ :color => ::String,
:size => ::Integer }`
```

**ソラ**: `:size` がない! ……ないこともある、というキーは、どう書くの?

**ハル**: キーの前に `?` をつける。渡さなくてもいい引数と同じ印だよ。

```rbs
{ size: Integer, ?note: String }
```

**ソラ**: じゃあ、`spec[:note]` は `String?` だ。ないときは `nil` になるから。

**ハル**: +👍

## 4. 落とし穴

**ハル**: 便利だけど、気をつけることがある。さっきの配列を、逆順に並べ替えてみよう。

```ruby
best = Report.new.best
best.reverse!
puts best[1] + 1
```

**ソラ**: `reverse!` で `[12, "Mug"]` になるから、`best[1]` は `"Mug"`。1 は足せない……落ちる!

**ハル**: では、Steep は?

**ソラ**: ……何も言わない。

**ハル**: タプルの型は、返したときの形。そのあとで並べ替えても、Steep は「2 番目は整数」と思ったまま。
`{ size: Integer }` と書いたハッシュから `delete(:size)` したときも、同じことになる。

**ソラ**: 型がうそになっちゃうんだ。

**ハル**: だから、作って返したあと、読むだけのものに使う。中身を変えながら使うなら、自分のクラスを作るほうがいい。

::: big accent
読むだけのものに
:::

::: unpin
:::

**ソラ**: sigfactory は、タプルやレコードを書いてくれるの?

**ハル**: [第8話（自分のコードの型推論）](your-own-code.md)の `infer_types` をオンにしていれば、レコードは書く。`spec` は、さっきの RBS と同じ形になるよ。
`best` のほうは、まだ広いほうの `Array[String | Integer]`。

**ソラ**: レコードなら、いつでも書いてくれるの?

**ハル**: いや。「あとでだれも中身を変えない」と確かめられたときだけ。さっきの落とし穴だね。タプルは、まだ試しているところ。

**ソラ**: 確かめられないなら、広い型か `untyped` を書く。うそよりはいい。

**ハル**: :ok:

::: summary ソラのまとめ
- タプル `[String, Integer]` は、何番目に何が入るかを書く。
- レコード `{ size: Integer }` は、どのキーに何が入るかを書く。なくてもいいキーは前に `?`。
- あとで中身を変えると、型と合わなくなることがある。Steep は気づかない。読むだけのものに使う。
:::

**ハル**: RBS の発展編はここまで。RBS の書き方は、[公式の説明(英語)](https://github.com/ruby/rbs/blob/master/docs/syntax.md) に全部のっているよ。

**ソラ**: もう読める気がする。

**ソラ**: :thanks:

**ハル**: :thanks:
