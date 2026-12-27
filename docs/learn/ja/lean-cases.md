---
title: "Lean 基礎編 5: 二つの場合に分ける"
---

::: summary この話の内容
スイッチを二度押すと元に戻るかな。すべての場合を調べて証明しよう。
:::

**ミナ**: お祭りの照明を切り替えるボタンがあるよ。二度押せば元に戻るって、どうやって証明するの?

**ハル**: 点灯か消灯かを `Bool` で表そう。値は `true` と `false` の二つ。縦棒ごとに、どの入力を何に変えるか決めるよ。

```lean
def flipLight : Bool → Bool
  | true => false
  | false => true

#eval flipLight (flipLight true)
```

**ミナ**: 結果は `true`。でも、初めが `false` のときも知りたい。

**ハル**: 入力を `b` と呼ぼう。`cases b` で、ありえる値ごとに目標を一つ作るんだ。

```lean
theorem twice (b : Bool) :
    flipLight (flipLight b) = b := by
  cases b
  · rfl
  · rfl
```

**ミナ**: 点が二つある。下の行を消すと何が残る?

**ハル**: 点は一つの目標に集中する印。最後の行を消すと `true` の場合が残るよ。両方とも具体的な値になれば、`rfl` で計算して確かめられる。

**ミナ**: 最初の行を `| true => true` に変えても成り立つかな?

**ハル**: 初めを `false` にして追ってみて。二度押しても `true` のまま。これが反例(counterexample)だよ。

::: summary ミナのまとめ
- 場合分けで可能性をすべて拾う。各場合に目標が一つずつできる。
:::

**ハル**: 次は「[何枚でも成り立つ?](lean-induction.md)」に進もう。
