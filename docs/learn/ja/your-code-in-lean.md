---
title: "Lean 発展編 5: 自分のコードを Lean へ"
---

::: summary この話の内容
自分のコードの型は、まだおもにテストで確かめている。それを証明に近づけるために、Ruby を小さな言葉に訳して、Lean に読ませる研究をしている。「何が起きるかわからない」も、Lean で書ける。
:::

## 1. 決まりごとに模型を作らない

**ソラ**: 自分のコードには、いろいろな決まりがあったよね。返り値とか、インスタンス変数とか。

**ハル**: 決まりごとに別の模型(model)を作ると、「Ruby はこう動く」を何度も書くことになる。写し間違いも、その数だけ増える。

**ハル**: だから、Ruby の動きを小さくまとめた言葉を 1 つだけ作る。

```mermaid
flowchart TB
  A["Ruby のコード"] -->|"訳す(テスト)"| B["小さな Ruby"]
  B -->|"決まり(証明)"| C["インスタンス変数の型"]
```

**ソラ**: 訳すところと、決まりのところに、分けたんだ。

## 2. 小さな Ruby

**ハル**: 本物は大きいので、もっと小さくしたものを見よう。インスタンス変数 `@used` 1 つだけの世界。

::: pin
```lean
inductive Code where
  | write (kind : Kind)
      -- @used = 0
  | both (first next : Code)
      -- 続けて実行
  | either (yes no : Code)
      -- if と else
  | anything
      -- eval(text)
```
:::

**ソラ**: `Kind` は、整数か、文字列か、`nil`。最後の `anything` って?

**ハル**: 「何が起きるかわからない」。文字列をコードとして動かす `eval(text)` は、`text` が何かわからないよね。

**ハル**: 次に、どう動くか。`Runs code before after` は「`code` を動かすと、`@used` が `before` から `after` になることがある」と読む。

```lean
inductive Runs :
    Code → Kind → Kind → Prop where
  | write :
      Runs (.write kind) before kind
  | both : Runs a before mid →
      Runs b mid after →
      Runs (.both a b) before after
  -- if と else は、どちらも通れる
  -- (省略)
  | anything :
      Runs .anything before after
```

**ソラ**: `write` は、前が何でも、書いた値になる。`anything` は……前が何でも、後ろも何でも!

::: big
何でも起きる
:::

**ハル**: 本物の研究では、これを `havoc`(大混乱)と呼んでいる。わからないものを「たぶん何もしない」と書くと、うその模型になる。だから、いちばん悪いほうに書く。

::: unpin
:::

## 3. 決まりと定理

**ハル**: 決まりは、書いている値の種類を集めるだけ。`anything` があったら、あきらめる。

::: pin
```lean
def kinds :
    Code → Option (List Kind)
  | .write kind => some [kind]
  | .both a b =>
      do return (← kinds a)
        ++ (← kinds b)
  | .either a b =>
      do return (← kinds a)
        ++ (← kinds b)
  | .anything => none
```
```lean
theorem kinds_hold (code : Code)
    (found : List Kind)
    (typed :
      kinds code = some found)
    (run : Runs code before after) :
    after ∈ found
```
:::

**ソラ**: 決まりのほうは、「両方から集めて、つなげる。どちらかがあきらめたら、全体もあきらめる」。

**ソラ**: 定理は、「もし型が決まって、コードを動かしたら、`@used` に入っている値は、集めた種類の中にある」。

**ハル**: 完璧。

**ソラ**: `anything` のときは?

**ハル**: `kinds` が `none` だから、「もし型が決まって」に合わない。定理は何も言わず、型も書かない。

**ソラ**: もし `anything` を見のがして、型を書く決まりにしたら?

**ハル**: 定理が証明できなくなる。`anything` のあとは何でも入りうるから。

::: big accent
見のがせない
:::

::: unpin
:::

## 4. 本物で動かす

**ハル**: 本物の小さな Ruby には、クラス、メソッドの呼び出し、繰り返し、モジュールを入れることも書ける。いくつか Ruby のコードを訳して、`Coupon` の `@used` の型を聞いてみた。どれも、`initialize` に `@used = 0` がある。

::: pin
| ほかにあるコード | Lean の答え |
| --- | --- |
| `puts "a"` を呼ぶメソッド | 整数 |
| `@used = "many"` と書くメソッド | 整数か文字列 |
| 下のクラス `GiftCoupon` で、文字列を書く | 整数か文字列 |
| `eval(text)` を呼ぶメソッド | 答えない |
| `send(name)` を呼ぶメソッド | 答えない |
| 別のクラス `Till` の中の `eval(text)` | 答えない |
:::

**ソラ**: 下のクラスで書いているのも、ちゃんと見ている。

**ソラ**: でも、最後のは? `Coupon` には関係ないクラスだよ。

**ハル**: `eval` の中身は、`Coupon` を開いて書きかえるコードかもしれない。

**ソラ**: そうか、「何でも起きる」だから。

**ソラ**: :think:

**ソラ**: それだと、`eval` が 1 つあるだけで、アプリ全体が `untyped` にならない?

**ハル**: そのままだと、そうなる。だから、「この呼び出しは、アプリのインスタンス変数を書きかえない」のような前提(premise)に、名前をつけて置けるようにしてある。

**ハル**: 名前をつけた前提は、定理の「もし」に入る。どの型がどの前提に頼っているかが、わかるんだ。

::: note
答えには、いつも `nil` もついてくる。まだ何も書いていないインスタンス変数を読むと、`nil` になるから。表では省いた。
:::

::: unpin
:::

## 5. 今、どこまで?

**ソラ**: これが完成したら、わたしのコードの型も「証明した」と言えるの?

**ハル**: 決まりの部分はね。でも、まだ途中だし、信じて使うところも残る。

::: pin
| 部分 | 今 |
| --- | --- |
| インスタンス変数と返り値の決まり | 小さな Ruby の上で証明した |
| Ruby から小さな Ruby へ訳すところ | テスト |
| 式の型(`@used = total` の `total` など) | 型チェッカーを信じる。定理の「もし」に入っている |
| 名前をつけた前提 | 証明しない。どの型が頼っているかを残す |
| ほかの決まり(引数、配列など) | テスト |
:::

**ハル**: sigfactory の中にも、これを使うスイッチがある。ただし実験用で、初期設定ではオフ。Lean で作ったプログラムも、自分で用意しないと動かない。

**ハル**: オンにすると、sigfactory が決めた型のうち、Lean も同じ答えを出したものだけを残す。

**ソラ**: Lean が、新しい型を足すことは?

**ハル**: ない。引っこめるだけ。Lean のプログラムが見つからないときも、型を残すのではなくて、引っこめる。

**ソラ**: 迷ったら `untyped`。いつもと同じだ。

**ハル**: :nod:

::: unpin
:::

::: note
本物は [CoreRuby.lean](https://github.com/meganemura/sigfactory/blob/main/verification/lean/CoreRuby.lean)、訳すところは [translator.rb](https://github.com/meganemura/sigfactory/blob/main/verification/semantics/translator.rb) にある。
:::

::: summary ソラのまとめ
- Ruby を小さな言葉に訳して、その上で決まりを証明する。
- わからないコードは「何でも起きる」と書く。すると、見のがす決まりは証明できない。
- 型が増えるように置いた前提には、名前をつけて、定理の「もし」に入れる。
- まだ研究の途中。スイッチは初期設定ではオフで、型を引っこめることしかしない。
:::

**ソラ**: 証明があっても、信じるところは残るんだね。Lean そのものは、信じていいの?

**ハル**: [次の話](what-proofs-rest-on.md) で、証明が何の上に立っているかを見よう。
