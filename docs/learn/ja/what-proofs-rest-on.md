---
title: "sigfactory 実例 6: 証明が立っている土台"
---

::: summary この話の内容
「証明した」と書いてあっても、何の上に立っているかで重さが違う。Lean に土台を聞く方法と、sigfactory の証明をまとめた一覧。最後に、自分の手元で動かす方法も。
:::

## 1. ずるをしてみる

**ソラ**: Lean が受けつけたら、本当に全部信じていいの?

**ハル**: ずるをしてみよう。「どんな値段も 0 円より安い」を「証明」する。

```lean
theorem free (price : Nat) :
    price < 0 := by
  sorry
```

```
warning: declaration uses `sorry`
```

**ソラ**: [第11話（Leanの定理の読み方）](reading-lean.md)の、`sorry` の警告だ。

**ハル**: もう 1 つ。`axiom` は **公理(axiom)**。「証明なしで、正しいことにする」という宣言。

```lean
axiom always_sunny : 1 = 2

theorem impossible : 2 + 2 = 5 := by
  have := always_sunny
  omega
```

**ソラ**: めちゃくちゃだ。今度は、Lean は何て言う?

**ハル**: 何も言わない。

**ソラ**: えっ。

**ハル**: 「1 = 2 が正しいなら、2 + 2 = 5」は、間違っていないからね。間違っているのは、土台のほう。

## 2. 土台を聞く

**ハル**: Lean には、「この定理は、何を証明なしで使っている?」と聞ける。

::: pin
```lean
#print axioms free
#print axioms impossible
```
```
'free' depends on axioms: [sorryAx]
'impossible' depends on axioms:
[always_sunny, propext, Quot.sound]
```
:::

**ソラ**: `sorryAx` は `sorry` のこと。`always_sunny` も、ちゃんとばれた。

**ソラ**: `propext` と `Quot.sound` は?

**ハル**: Lean に最初から入っている公理。よく出てくるのは、あと 1 つの `Classical.choice` と合わせて 3 つ。Lean のたくさんの証明が、この 3 つの上に立っている。

::: unpin
:::

**ハル**: [型の取り消し](take-types-back.md) の定理と、[自分のコード](your-code-in-lean.md) の本物の定理にも聞いてみよう。

```
'Removal.run_is_greatest' depends on
axioms: [propext, Classical.choice,
Quot.sound]

'Sigfactory.CoreRuby.
  inferIvarType_sound'
depends on axioms: [propext,
Classical.choice, Quot.sound]
```

**ソラ**: いつもの 3 つだけ!

**ハル**: +👍

## 3. もう 1 つの土台

**ハル**: 正直に言うと、sigfactory にも、違う土台のものがある。Devise という gem の契約(contract)の定理。

::: pin
```lean
theorem current_user_is_optional :
    runtime "current_user" =
      .optionalModel := by
  native_decide
```
```
… depends on axioms: [propext,
 Classical.choice, Quot.sound,
 ….native_decide.ax_1_1]
```
:::

**ソラ**: 最後に、知らないのがいる。

**ハル**: `native_decide` は、「コンパイルして、速く計算して確かめて」。計算の答えを、証明なしで信じるという印がつく。

**ソラ**: [契約の証明](prove-a-contract.md) の `decide +kernel` とは違うの?

**ハル**: あちらは、Lean の **カーネル(kernel)** が計算する。カーネルは、証明を 1 歩ずつ確かめる、Lean の中心の小さな部分。
`native_decide` は、もっと大きなコンパイラまで信じることになる。

**ハル**: [答え合わせ](check-the-answer.md) の、Shop アプリの答え合わせもそう。`#guard` という命令で、カーネルを通さずに関数を動かしている。

| やり方 | 信じるもの |
| --- | --- |
| ふつうの証明、`decide +kernel` | カーネルと、いつもの公理 |
| `native_decide`、`#guard` | それに加えて、Lean のコンパイラと、動かすしくみ |
| 本物を動かして比べる | 試した分だけ |

**ソラ**: どれも役に立つけど、重さが違うんだね。

::: unpin
:::

## 4. 主張は人が読む

**ソラ**: 土台がきれいなら、安心?

**ハル**: もう 1 つ残っている。[第11話（Leanの定理の読み方）](reading-lean.md)では、Lean が証明を調べてくれたね。人が読むのはどこだった?

**ソラ**: 「人は主張を読む」。

**ハル**: 「もし」のところも、よく読む。もし前提(premise)が、どうやっても成り立たないものだったら?

**ソラ**: ……何にも当てはまらない定理になる。証明はできるのに、中身は空っぽ。

**ハル**: 本当にあったんだ。[自分のコード](your-code-in-lean.md) の定理を作っているとき、前提の 1 つが強すぎて、どう動かしても成り立たなかった。Lean は合格と言っていた。
定理を読み直して気づき、「プログラムの中に実際に書いてあるところだけ」に直した。

**ソラ**: Lean は「正しいか」を見て、「意味があるか」は人が見る。

**ハル**: :nod:

## 5. 全部まとめると

**ハル**: [第12話（証明できた範囲）](what-is-proved.md)の表を、実例集で見たことに合わせて、くわしくしよう。

::: pin
| Lean で証明したこと | どの世界の話か |
| --- | --- |
| 多くの契約で、型がメソッドの答えに合う | 契約ごとの模型(model) |
| 引っこめたあとの型は、閉じた中で最大 | どんな一覧でも |
| 答え合わせの係は、間違いを見のがさない | どんな一覧でも |
| 渡すだけの引数は、渡す先と同じ型 | メソッドの模型。初期設定ではオフ |
| Lean で書いた、インスタンス変数と返り値の決まり | 小さな Ruby。実験中 |
:::

::: pin
| 証明していないこと | かわりの証拠 |
| --- | --- |
| 模型が、本物の Rails と合う | 人が読み、本物を動かして比べる |
| 残りの契約の型 | 本物を動かした結果を、模型と比べる |
| アプリの事実(facts)を正しく読む | テスト |
| Ruby のコードを、模型の形に正しく読み取る | テスト、答え合わせ |
| 自分のコードの型を、ふだん決めている Ruby の決まり | テストとプローブ |
| [第9話（引数に必要な型）](what-it-needs.md)の `interface` の決まり | テスト |
| RBS のパーサと型チェッカー | 信じて使う |
| ソラのアプリの RBS | Lean は見ていない |
:::

**ソラ**: 「sigfactory は Lean で何を証明しているの?」って聞かれたら……。

**ソラ**: 「契約の型の選び方、引っこめ方、書き方の決まりが正しいこと。それに、多くの契約では、型が模型の答えに合うこと。模型と本物の間は、動かして確かめている」。

**ハル**: +🎉

::: unpin
:::

## 6. 自分で動かす

**ハル**: 実例集のコードは、ファイルが 1 つあれば動く。

- [ブラウザで動かす](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean)。何も入れなくていい。
- 手元に [Lean](https://lean-lang.org/install/) があるなら、sigfactory のリポジトリで、次のように。

```
$ lean \
  docs/learn/examples/proofs.lean
$ lean \
  verification/lean/Withdrawal.lean
```

**ハル**: 1 つ目は、`#eval` と `#print axioms` の答えを出す。2 つ目は、[型の取り消し](take-types-back.md) の本物。何も言わなければ合格だよ。

**ソラ**: 定理の数字を変えて、断られるところも見てみる。

**ハル**: いい練習になるよ。

::: summary ソラのまとめ
- `#print axioms` で、定理が証明なしで使っているものがわかる。`sorry` は、かならずそこに出る。
- `native_decide` や `#guard` は、Lean のコンパイラも信じる。ふつうの証明より、土台が広い。
- 前提がどうやっても成り立たない定理は、中身が空っぽ。それに気づくのは、人の仕事。
- 「何を証明したか」は、「どの世界の話か」と合わせて言う。
:::

**ハル**: sigfactory の実例集は、ここまで。もっと知りたくなったら、[検証の文書(英語)](https://github.com/meganemura/sigfactory/blob/main/docs/verified-rbs-generation.md) と [Lean のファイル](https://github.com/meganemura/sigfactory/tree/main/verification/lean) へどうぞ。

**ソラ**: 「証明した」って言葉、前より好きになった。

**ソラ**: :thanks:

**ハル**: :thanks:
