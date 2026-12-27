---
title: "RBS 基礎編 2: 間違いを一つ見つける"
---

::: summary この話の内容
Ruby と RBS を別のファイルに置く。Steep の指摘を読んで直そう。
:::

**ミナ**: チケットの枚数を文字列で渡したら、RBS が止めてくれる?

**ハル**: Ruby はそのまま動くよ。ここでは型チェッカー(type checker)の Steep に、実行前に見比べてもらおう。

**ハル**: 手元で試すなら Ruby と [Steep](https://github.com/soutaro/steep) が使える環境で、空のフォルダを一つ用意してね。まず `lib/ticket.rb` にこれを書こう。

```ruby
class Ticket
  def price(count)
    count * 300
  end
end

Ticket.new.price("2")
```

**ミナ**: 1 枚 300 円のチケットだね。`sig/ticket.rbs` には整数を受け取って整数を返す、と書くよ。

```rbs
class Ticket
  def price: (Integer count) -> Integer
end
```

**ハル**: 読む場所は `Steepfile` で教えるよ。`lib` と `sig` の隣に置いてね。

```ruby
target :app do
  signature 'sig'
  check 'lib'
end
```

**ミナ**: どこが間違ってるか、予想してから動かしてみるね。

```sh
steep check
```

**ハル**: 指摘の最初の行を折り返したよ。

```
lib/ticket.rb:7:17: [error]
Cannot pass a value of type `::String`
as an argument of type `::Integer`
```

**ミナ**: 7 行目の `"2"` だ! `::String` は文字列だよね。

**ハル**: うん。先頭の `::` は一番外側から名前を探す印だよ。`price(2)` に直して、もう一度調べよう。

**ミナ**: 指摘が消えた。でも 300 を 30 と打ち間違えても整数のままだね。

**ハル**: そこは `Ticket.new.price(2) == 600` になるかテストしよう。

::: summary ミナのまとめ
- 呼び出し、型の宣言、メソッドの中身を見比べる。計算の正しさは別に試す。
:::

**ハル**: 次は「[名前がないときは?](rbs-shapes.md)」に進もう。
