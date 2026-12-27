---
title: "RBS 発展編 2: 「何でもいい」の書き分け"
---

::: summary この話の内容
「何でもいい」と読める型は 4 つある。`untyped`、`top`、`void`、`boolish`。どこに、どれを書くかの話。
:::

## 1. 何でも受け取る

**ソラ**: 渡したものを画面に出すメソッドを書いたよ。引数は何でもいいから、`untyped`。

::: pin
```ruby
# lib/memo.rb
class Memo
  def add(value)
    puts "memo: #{value.upcase}"
  end
end
```

```rbs
class Memo
  def add: (untyped value) -> void
end
```
:::

**ハル**: `add(1)` を呼んだら?

**ソラ**: `1.upcase` になって……落ちる。でも、Steep は何も言わなかったよ。

**ハル**: `untyped` は「調べないで」だからね。渡すところだけでなく、中で `value` に何をしても調べない。

**ハル**: `untyped` を `top` に変えてみよう。

```
lib/memo.rb:4:24: [error]
Type `top` does not have method `upcase`
```

**ソラ**: 今度は見つかった!

**ハル**: `top` は、何でも入る箱。何が入っているかわからないから、`upcase` があるとは言えない。

**ソラ**: `untyped` も、「わからない」だったよね?

**ハル**: わからないときの態度が違う。`untyped` は「わからないから、調べない」。`top` は「わからないから、確かめるまで使わせない」。

**ソラ**: じゃあ、`top` の値には何もできないの?

**ハル**: そのまま `"#{value}"` で文字にすることはできる。それに、文字列だと確かめたあとなら、`upcase` も呼べる。

::: unpin
:::

```ruby
case value
when String then puts "memo: #{value.upcase}"
else puts "memo: #{value}"
end
```

**ソラ**: `when String` の行では、もう文字列だとわかっているからね。

**ハル**: +👍

## 2. 使わないで

**ハル**: 次は、返り値の「何でもいい」。[第3話（RBSの読み方）](reading-rbs.md)で見た `void` だよ。

**ソラ**: 「返り値は使わないでね」。使ってみると?

```ruby
result = Memo.new.add("milk")
result.size
```

```
Type `void` does not have method `size`
```

**ソラ**: 止めてくれた。でも、`add` の最後は `puts` だから、返ってくるのは `nil` だよね。`-> nil` とは書かないの?

**ハル**: `-> nil` は約束になる。「この先もずっと、`nil` を返します」。
`-> void` は、「何か返るけど、変わるかもしれないから、当てにしないで」。

**ソラ**: 約束しないほうが、いいことがある?

**ハル**: あとで、最後に `true` を返すように変えたとする。`nil` と書いていたら、RBS も直すことになる。`void` なら、そのままでいい。

## 3. if に使うだけ

**ハル**: 最後は `boolish`。配列の `select` に出てくる。

```rbs
def select: () { (E element) -> boolish } -> Array[E]
```

**ハル**: `E` は、配列に入っているものの型。`{ }` の中は、渡すブロックの型だよ。

**ソラ**: ブロックは、要素を 1 つ受け取って、`boolish` を返す。

**ハル**: では、これは何になる?

```ruby
[3, nil, 5].select { |n| n }
```

**ソラ**: `nil` が消えて、`[3, 5]`。……このブロック、`true` も `false` も返していないね。

**ハル**: Ruby の `if` は、`nil` と `false` のほかを、全部「はい」とみなす。`select` も同じ。
だから `boolish` は、「`if` で使うだけだから、何を返してもいい」。

**ハル**: `bool` は `true` と `false` だけ。ここが `bool` なら、Steep は `{ |n| n }` に注意を出す。

## 4. 仲間外れは 1 つ

**ソラ**: `top` と `void` と `boolish`。どれも、結局「何でも」だよね?

**ハル**: 鋭い。型としては、3 つとも同じ「いちばん上」なんだ。RBS の説明にも、そう書いてある。`boolish` は、中身がこうなっている。

```rbs
type boolish = top
```

**ハル**: 違うのは、読む人に伝えること。`void` は「使わないで」、`boolish` は「`if` で使うだけ」。

**ソラ**: じゃあ、`untyped` だけが仲間外れだ。

**ハル**: そう。`untyped` は、上にも下にもなれる特別な型。上として、どんな値も入れられる。下として、どの箱にも入れられる。だから、何をしてもエラーにならない。

| 書き方 | 言っていること |
| --- | --- |
| `top` | 確かめてから使って |
| `void` | 使わないで |
| `boolish` | `if` で使うだけ |
| `untyped` | 調べないで |

**ソラ**: sigfactory が書く `untyped` を、全部 `top` にしたら安全になる?

**ハル**: 型がわからないだけで、コードは正しいことが多い。`top` にすると、正しいメソッド呼び出しまで全部エラーになってしまう。
だから sigfactory は、わからないところに `untyped` と書く。

::: summary ソラのまとめ
- `untyped` は「調べない」、`top` は「確かめるまで使わせない」。
- 返り値を使ってほしくないときは `void`。`nil` と書くと約束になる。
- `if` で使うだけの値は `boolish`。
- `top` と `void` と `boolish` は、型としては同じ。伝えることが違う。
:::

**ソラ**: 「何でもいい」と「`Customer` だけ」の間はないの?

**ハル**: ある。[次の話](interfaces.md) は、その話。
