---
title: "RBS 基礎編 3: 名前がないときは?"
---

::: summary この話の内容
宛名が空のときの動きを考える。配列やブロックの型も読んでみよう。
:::

## 1. 名前を省くとどうなる?

**ミナ**: 受付で名札を印刷したい。名前を書かずに来た人はどうしよう?

**ハル**: 名前がないときは Ruby の `nil` を渡そう。文字列か `nil`、どちらでもいい型を `String?` と書くよ。

```ruby
class Badge
  def label(name)
    return "Guest" if name.nil?
    name.upcase
  end
end
```

**ミナ**: `nil` なら先に戻るから、最後の行では文字列だけが残るね。

**ハル**: そう。次の二つのうち、今のメソッドに合うのはどっちかな?

```rbs
def label: (String?) -> String
def label: (?String) -> String
```

**ミナ**: `label(nil)` は呼べるけど、`label()` は引数が足りない。だから上かな?

**ハル**: 正解。前の `?` は省略可能な引数(optional argument)。下なら Ruby でも `def label(name = "Guest")` のように初期値を用意するよ。

## 2. 名簿をまとめて渡す

**ミナ**: `["Kai", nil]` みたいにまとめて渡せる?

**ハル**: 配列(array)の要素の型を角括弧に入れよう。`String?` は `String | nil` の略で、縦棒は「どちらか」を表すよ。こういう型を合併型(union type)というんだ。

```rbs
def labels: (Array[String?]) -> Array[String]
```

**ミナ**: 受け取る配列には `nil` があっても、返す配列は全部文字列だね。

**ハル**: うん。じゃあ結果を一つずつ印刷する処理を呼び手から渡したいときは?

```ruby
def print_each(names)
  names.each { |n| yield label(n) }
end
```

```rbs
def print_each: (Array[String?]) { (String) -> void } -> void
```

**ミナ**: 波括弧の中にも矢印がある!

**ハル**: そこがブロック(block)の型。`yield` で文字列を一つ渡すよ。`void` は返り値を使わないという約束。外の `void` は `print_each` を呼ぶ人への約束だね。

## 3. 自分で書いてみる

**ミナ**: 名札に席番号も付けたい。番号が決まっていない人もいるよ。

**ハル**: じゃあ `seat:` というキーワード引数(keyword argument)を使おう。名前を付けて渡す引数だよ。次の Ruby に合う型を、答えを見る前に書いてみて。

```ruby
class Badge
  def tag(name, seat: nil)
    text = name || "Guest"
    seat ? "#{text} (#{seat})" : text
  end
end

Badge.new.tag("Kai", seat: 7)
```

**ミナ**: `seat:` を省けば初期値が `nil` になる。`seat: nil` と書いてもいい。両方を表すには `?` が二つ?

```rbs
class Badge
  def tag: (String? name, ?seat: Integer?) -> String
end
```

**ハル**: そのとおり。前の `?` は席番号の指定を省ける印、後ろの `?` は値が `nil` でもいい印。名前も席もないときは何が返るかな?

**ミナ**: `Badge.new.tag(nil)` なら `"Guest"`。文字列を返す約束は守れるね。

::: summary ミナのまとめ
- 値がないときは `nil`。引数そのものを省いていいかどうかは別に書く。
:::

**ハル**: 次は「[bot は何の略?](bot-and-top.md)」に進もう。
