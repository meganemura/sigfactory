---
title: "Lean 基礎編 2: 計算に名前をつける"
---

::: summary この話の内容
枚数から金額を求める関数を作る。入力と出力の型を読んでみよう。
:::

**ミナ**: 毎回 300 を掛ける代わりに、「この枚数でいくら?」と聞きたいな。

**ハル**: その計算に `ticketCost` と名前をつけよう。入力を受け取って結果を返す仕組みを関数(function)というよ。

```lean
def ticketCost (count : Nat) : Nat :=
  count * 300

#check ticketCost
#eval ticketCost 2
```

**ミナ**: `Nat` が二つあるね。どっちも 0 から始まる自然数?

**ハル**: そう。最初は枚数 `count` の型。次は金額の型。`:=` の後に計算を書く。`#check` では `ticketCost (count : Nat) : Nat` と出るね。引数名を省けば `Nat → Nat`、自然数を受け取って自然数を返す、という型だよ。

**ミナ**: `ticketCost 2` は 600 になった。3 枚分に手数料 50 円を足すなら `ticketCost 3 + 50` かな?

**ハル**: うん。じゃあ `ticketCost (3 + 1)` と `ticketCost 3 + 1` は同じ金額かな?

```lean
#eval ticketCost (3 + 1)
#eval ticketCost 3 + 1
```

**ミナ**: 1200 と 901 だ。括弧があると 1 枚増えて、ないと 1 円増える!

::: summary ミナのまとめ
- 関数は入力を受け取り、値を返す。空白で引数を渡せる。
:::

**ハル**: 次は「[計算から証明へ](lean-claims.md)」に進もう。
