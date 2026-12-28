---
title: "RBS × Lean 2: 前提を弱くすると何が増える?"
---

::: summary この話の内容
名札の片方の分岐は `nil` を返す。結論をそのままに、使える場面を増やす一般化を試そう。
:::

## 1. 使えないのはどの前提?

**ミナ**: 支払い済みなら `"Paid"`、まだなら `nil` を返す名札だよ。返り値の型は `String?`、つまり文字列か `nil`。どっちを返しても合ってるよね?

**ハル**: うん。ところが[二つの文字列を使った証明](reuse-a-theorem.md)の `twoTexts` は、両方が文字列だという前提を求める。払っていないときの `nil` で困るね。

**ミナ**: だったら前提を「左右とも文字列か `nil` のどちらか」に変えようよ。

**ハル**: それが前提を弱めるということだよ。前の条件を満たせば新しい条件も満たす。逆はどうかな?

**ミナ**: 「Paid」と `nil` の組が、新しい方だけに入るよ!

## 2. 結論は一文字も変えない

**ハル**: [Lean のファイル](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean)で `namespace Badge` を探してね。`pick b x y` は条件 `b` で `x` か `y` を選ぶ。`Fits` は「文字列か値なし」を表すよ。

**ミナ**: 前は `hx : x = .text` だったね。今度は `hx : Fits x` でいいんだ。

```lean
theorem bothFit (b : Bool) (x y : Kind)
    (hx : Fits x) (hy : Fits y) :
    Fits (pick b x y) := by
  rcases eitherBranch b x y with left | right
  · rw [left]
    exact hx
  · rw [right]
    exact hy
```

**ハル**: ここでも `eitherBranch` を使ったよ。左の道なら「結果は `x`」と分かる。`rw [left]` で目標の中の結果を `x` に置き換えると、何が残る?

**ミナ**: `Fits x` だ。`hx` にもうあるから、`exact hx` で渡すだけ。文字列か `nil` かまで調べなくていいんだね。

**ハル**: これが一般化(generalization)だよ。結論の `Fits (pick b x y)` は同じで、使える場面が増えた。前提は弱くなって、定理としては強くなったね。

## 3. 元の名札と新しい名札

**ミナ**: じゃあ、本当に私の名札でも使ってみたい。

```lean
theorem captionFits (b : Bool) :
    Fits (pick b .text .absent) := by
  exact bothFit b .text .absent
    (Or.inl rfl) (Or.inr rfl)
```

**ハル**: `Or.inl rfl` は「文字列か値なしか」の左、`Or.inr rfl` は右を示すよ。これで `b` がどっちでも、返る種類が `String?` に収まると分かった。

**ミナ**: 両方が文字列だったときの定理も、今の定理から作れる?

```lean
example (b : Bool) (x y : Kind)
    (hx : x = .text) (hy : y = .text) :
    Fits (pick b x y) :=
  bothFit b x y (Or.inl hx) (Or.inl hy)
```

**ハル**: 作れたね。`hx` と `hy` から、どちらも文字列だと分かる。だから両方で左の選択肢を使えるんだ。

**ミナ**: 逆に、最初の定理だけから新しい方を言うことはできないの?

**ハル**: 文字列しか扱えない定理を何度使っても、`nil` の場合の理由にはならないよ。新しい証明では「結果は左右のどちらか」という、もっと手前の定理に戻ったんだ。

## 4. どこまで弱められる?

**ハル**: 右の前提 `hy` を丸ごと消したらどうなる? 未払いのときに `nil` の代わりに整数の `0` を返すとしよう。

**ミナ**: `b` が `false` のとき、数が返る。数は文字列でも `nil` でもないよ。

**ハル**: これが反例(counterexample)。`¬` は「成り立たない」。もし `Fits` が成り立つと仮定しても、どちらの等式も数とは一致しないよ。

```lean
example : ¬ Fits (pick false .text .number) := by
  intro h
  rcases h with h | h <;> cases h
```

**ミナ**: RBS を `String | Integer | nil` にしたら通るかな?

**ハル**: それは返してよい値を増やすから、呼び手への約束が変わるよ。今回は呼び手が `String?` を頼りにしている。その約束を守ったまま、どんなコードに同じ証明を使えるかを考えたんだ。

::: summary ミナのまとめ
- 古い前提から新しい前提が言えるか、新しい方だけが許す例はあるか、結論は同じかを確かめる。
:::

**ハル**: [次は sigfactory の実際の定理](axioms-and-facts.md)を見よう。どこまで一般化しているかな?
