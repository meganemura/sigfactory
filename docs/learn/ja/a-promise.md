---
title: "これから 第15話: 贈り物のひと言"
---

::: summary この話の内容
エージェントが Shop アプリの型を書くよ。約束が破れそうな呼び出しを探して、印刷の前に一行だけ検査を足そう。
:::

## 1. 店の決まり

**ソラ**: 贈り物に添えるメッセージは文字列。文字列の `"42"` はいいけど、整数の `42` は受け付けない決まりだよ。

**ハル**: Shop アプリに印刷のコードを足そう。メッセージは、値を文字で送るための形式、JSON で届くよ。`JSON.parse` で Ruby の値に戻すんだ。

**ハル**: 下の出力と行番号をそろえるには、先頭のファイル名のコメントを省いて保存してね。

```ruby
# app/models/gift_printer.rb
class GiftPrinter
  def read(text)
    value = JSON.parse(text)
    print_label(value)
  end

  private def print_label(value) = puts(value)
end
```

**ソラ**: 文字で届くなら、戻した値も文字列じゃないの?

**ハル**: `JSON.parse('42')` の結果は整数の `42` だよ。文字列にするには `'"42"'` のように、内側にも引用符が要るんだ。

**ソラ**: 店の決まりを伝えて、コードを書くのを手伝うエージェントに、足りない型を書いてもらったよ。

```rbs
# sig/gift_printer.rbs
class GiftPrinter
  def read: (String text) -> void
  private def print_label: (String value) -> void
end
```

**ハル**: これはエージェントが書いた約束(promise)だよ。sigfactory が導出した型(derived type)とは分けて考えよう。印刷のメソッドは非公開だから、まずはクラスの中の呼び出しを見よう。

## 2. 弱い所を探す

**ハル**: コードから型を推論する設定をオンにしよう。初期設定ではオフだよ。

```ruby
# config/sigfactory.rb
Sigfactory.infer_types = true
```

**ソラ**: Shop アプリでこのファイルだけを指定したよ。出力は指摘の一部を抜き出して折り返してあるよ。

```
$ bundle exec sigfactory assumed --leaks sig/gift_printer.rbs
sig/gift_printer.rbs:3: possible leak
(rule) for value of GiftPrinter#print_label
(written `String`): the value passed at
app/models/gift_printer.rb:4 is untyped
```

**ハル**: 先頭は約束を書いた場所、次は値を渡す呼び出しの場所だよ。型チェッカーにはその値の型が分からない。ここが約束の破れそうな所(leak)だね。

## 3. 印刷の前に

**ソラ**: 数値は受け付けない店だから、呼び出しの直前で確かめよう。

```ruby
raise TypeError unless String === value
```

**ハル**: Ruby 標準の `String.===` で文字列かどうかを調べて、違ったら印刷の前にエラーで止めるんだね。数値も受け付ける店なら、書いた型を見直すところだよ。

**ソラ**: 文字列の `"42"` は印刷できた。数値の `42` は `TypeError` で止まったよ。でも、同じコマンドでまだ指摘が出るんだ。

```
sig/gift_printer.rbs:3: possible leak
(argument) for value of GiftPrinter#print_label
(written `String`): a call of `print_label`
that the checker follows to no method
passes `untyped`.
```

**ハル**: 今の呼び出しで数値を止められたね。でもチェッカーは、どのメソッドが呼ばれるかをたどれなかった。検査をもう一度書いても、その疑問には答えられないよ。

**ソラ**: じゃあ、こっちは？

```
sig/gift_printer.rbs:2: possible leak
(rule) for text of GiftPrinter#read
(written `String`): no call the checker
read reaches it.
```

**ハル**: それは別の約束だよ。チェッカーには `read` の呼び出しが見つからなかった。次は誰が `read` に何を渡すか調べよう。

**ハル**: 続きは [RBS 発展編](bot-and-top.md) か [Lean 発展編](prove-a-contract.md) へどうぞ。
