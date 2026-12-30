---
title: "RBS × Lean 3: 公理なしでどこまで言える？"
---

::: summary この話の内容
名札の証明を調べてから、sigfactory が証明した分岐の定理と、アプリの型について目指すところを見比べます。
:::

## 1. 名札を配っていい？

**ミナ**: お祭りの名札で、支払い済みなら `"Paid"`、まだなら `nil` を返すんだったね。[前の話](weaker-premises.md)で返り値の型を確かめたけど、何を信じていいことにしたの？

**ハル**: Lean で証明を与えずに認める命題を公理(axiom)と呼ぶよ。[名札のコード](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean)の最後で、`captionFits` が使った定理の先までたどってみよう。

```lean
#print axioms captionFits
```

```
'Badge.captionFits' does not depend on any axioms
```

**ミナ**: 公理はゼロ！ じゃあ未払いの人に「Paid」と出る心配もない？

**ハル**: 左右を入れ替えてみよう。未払いなら文字列を返すけど、文字列は `String?` に収まるよね。証明したのは `pick` が選ぶ値の種類だけ。表示する相手が正しいかも、Ruby がこのモデルどおりに動くかも、この定理では調べていないよ。

**ミナ**: `paid ? nil : "Paid"` に変えたら、型検査ツールの Steep は通ったのに、`caption(false)` が `"Paid"` になったよ。「文字列が出るのは支払い済みのとき、かつそのときだけ」と書ける？

```lean
def paidOnly (b : Bool) (result : Kind) : Prop :=
  result = .text ↔ b = true

example (b : Bool) : paidOnly b (pick b .text .absent) := by
  cases b <;> simp [paidOnly, pick]

example : ¬ paidOnly false (pick false .absent .text) := by
  simp [paidOnly, pick]
```

**ハル**: `↔` が「両方向に成り立つ」という印だよ。最初の例では `cases` で支払いの有無に分けてから、`simp` で定義を使って式を簡単にしたよ。次の例は左右を逆にしたら未払いで決まりが破れる、という証明。これでも文字列の中身までは見ていないね。

## 2. 分岐がいくつあっても

**ミナ**: 受付で会員かどうかも聞くことになったよ。分岐が増えるたびに証明を書き直すの？

**ハル**: [sigfactory の分岐の証明](https://github.com/meganemura/sigfactory/blob/main/verification/lean/BranchReturn.lean)を見よう。質問の先に次の質問か答えがある。こうしてできる木(tree)の行き止まりを葉(leaf)と呼ぶよ。木が有限なら、どんな形でも `result_is_leaf` が使えるんだ。

**ミナ**: [最初の定理](reuse-a-theorem.md)では「左か右」。木なら「結果は葉のどれか」だね。葉に数値が混ざっていても？

**ハル**: うん。次の `result_covered` で初めて「どの葉も許された型に収まる」という前提 `verified` を使うよ。これが証明の最後の一行だよ。

```lean
(List.all_eq_true.mp verified) _ (result_is_leaf choices tree)
```

**ミナ**: 全部の葉で成り立つことを、実際に選ばれた葉に使ったんだ。数値が許されないのに葉にあったら、今度は前提を満たせないね。

## 3. アプリの型が定理になるまで

**ミナ**: じゃあ、アプリの RBS を見たら、その証明も読めるの？

**ハル**: それは [sigfactory が目指すところ](https://github.com/meganemura/sigfactory/blob/main/docs/goals.md#the-ideal-for-derived-types)だよ。たとえば、名札の文字列を読むだけのメソッドがあるとしよう。ほかのアプリでも使い回せるのは何かな？

**ミナ**: 「保存した値をそのまま読むなら、その値の型を使える」という規則かな。何を保存したかはアプリごとに違うよね。

**ハル**: そう。土台になる公理は小さく保ちたい。Ruby のコアと標準ライブラリの振る舞いは RBS に付属する型宣言を信頼する。読み出しのようなコードの形ごとの規則は、一度 Lean で証明して使い回す。証明した規則を Lean で公理として宣言する必要はないよ。

**ミナ**: そこに、起動したアプリとバージョンを固定した gem から分かる事実(facts)を足すんだね。

**ハル**: そこから導いた一つひとつの型宣言を定理にして、別の人やエージェントが根拠をたどれるようにしたいんだ。

**ミナ**: 今はどこで止まるの？

**ハル**: たとえば Rails の `where` に渡すキーとテーブルのカラムの関係は、Ruby のコアだけからは出てこない。今は Rails の動作についての契約にも頼っているよ。規則から導出した型(derived type)にも前提が残る。エージェントが書いた型はまた別で、書いただけでは根拠にならないんだ。

::: summary ミナのまとめ
- 公理を調べたら、次は定理の結論と前提を読む。モデルと実際のコードが対応する根拠も探そう。
:::

**ハル**: [実例集で型の前提を調べてみよう](what-proofs-rest-on.md)。
