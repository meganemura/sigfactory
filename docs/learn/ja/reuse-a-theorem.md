---
title: "RBS × Lean 1: 一つの定理を次の証明に使う"
---

::: summary この話の内容
名札の文字は、支払いが済んだときだけ表示したい。RBS で返り値を決めて、Lean で分岐の先をたどろう。
:::

## 1. 名前の横に何を出す?

**ミナ**: ミナです。お祭りの受付で、支払い済みの人だけ名札に「Paid」と出したいんだ。まだの人には何も出さないよ。

```ruby
class Badge
  def caption(paid)
    paid ? "Paid" : nil
  end
end
```

**ハル**: ハルだよ。`paid` が `true` なら文字列の `"Paid"`、`false` なら値がないことを表す `nil` だね。返り値の型(return type)を RBS で書けるかな?

**ミナ**: `bool` は `true` か `false`。返ってくるのは文字列か `nil` だから、こうかな。

```rbs
class Badge
  def caption: (bool paid) -> String?
end
```

**ハル**: うん。最後の `?` が「`nil` もいいよ」という印。Ruby の `?` は二つの行き先を選ぶ記号だから、役目が違うね。

**ミナ**: じゃあ、左右を入れ替えて、未払いの人に「Paid」と出しても、この型には合っちゃう?

**ハル**: そこが大事。型に合うかと、支払いの決まりを守るかは別の問いだよ。まず「どちらに進んでも、返り値が型に収まる」と言える理由を考えよう。

## 2. 分岐を一つだけ取り出す

**ハル**: Lean で小さな模型(model)を作るよ。文字列の中身を忘れて、文字列、値なし、数の三種類だけ残そう。数はあとで間違った例に使うよ。

**ハル**: [ブラウザで証明を開いて](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean)、`namespace Badge` を探してね。このシリーズのコードが順に並んでいるよ。

```lean
inductive Kind where
  | text | absent | number

def pick (paid : Bool) (yes no : Kind) : Kind :=
  if paid then yes else no

def Fits (k : Kind) : Prop :=
  k = .text ∨ k = .absent
```

**ミナ**: `pick` は、支払い済みなら `yes`、そうでなければ `no` を選ぶ。`Fits` はどっちを選ぶの?

**ハル**: `Fits` は「その種類は `String?` に収まるか」という命題(proposition)だよ。`Prop` は命題の型。`∨` は「または」だから、文字列か値なしなら成り立つね。

## 3. 小さな定理に名前を付ける

**ミナ**: 支払いのことを知らなくても、`pick` の結果は左右どちらかの値だよね。

**ハル**: それを定理(theorem)にしよう。`b` はどちらへ進むか、`x` と `y` は左右の種類だよ。`cases b` で `false` と `true` の順に調べるんだ。

```lean
theorem eitherBranch (b : Bool) (x y : Kind) :
    pick b x y = x ∨ pick b x y = y := by
  cases b
  · exact Or.inr rfl
  · exact Or.inl rfl
```

**ミナ**: 最初は `y` になるから、「または」の右の式を示すの？

**ハル**: うん。`Or.inr` は「または」の右の主張を、`Or.inl` は左の主張を示すよ。選んだあとは計算すれば `y = y` か `x = x`。それを `rfl` で閉じるんだ。

## 4. 次は支払いの有無を調べずに済む

**ハル**: まず簡単な名札で試そう。支払い済みなら「Paid」、まだなら「Pending」。両方が文字列なら、結果は `String?` に収まると言えるかな?

**ミナ**: さっきの定理で、答えは `x` か `y`。どっちも文字列だと分かってるから、言えるよ。

```lean
theorem twoTexts (b : Bool) (x y : Kind)
    (hx : x = .text) (hy : y = .text) :
    Fits (pick b x y) := by
  rcases eitherBranch b x y with left | right
  · exact Or.inl (left.trans hx)
  · exact Or.inl (right.trans hy)
```

**ハル**: `hx` は「`x` は文字列」、`hy` は「`y` は文字列」という前提(premise)。`rcases` は `eitherBranch` の答えを受け取って、二つの道に分けるよ。

**ミナ**: `left.trans hx` は「結果は `x`」「`x` は文字列」をつないで「結果は文字列」だね。最後はどちらも `Or.inl` なの?

**ハル**: 今度の「または」は `Fits` の中の「文字列か値なしか」だよ。どっちの道から来ても文字列だから、両方とも左でいいんだ。

**ミナ**: でも、私の名札は片方が `nil` だよ。せっかく証明したのに、使えないね。

::: summary ミナのまとめ
- 最初の定理で分岐の動きを調べた。次の定理では、その結論と左右の型をつないだ。
:::

**ハル**: [次は前提を弱くしてみよう](weaker-premises.md)。結論を変えずに、ミナの名札にも使えるかな?
