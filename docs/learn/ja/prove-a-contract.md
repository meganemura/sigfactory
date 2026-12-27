---
title: "Lean 発展編 1: 契約を 1 つ証明する"
---

::: summary この話の内容
[第12話（証明できた範囲）](what-is-proved.md)では、証明が 1 行で終わる契約(contract)を見た。今度は、場合分けのいる契約を 1 つ、Rails のコードから型になるまで追いかける。[第10話（テストと証明）](test-and-proof.md)、[第11話（Leanの定理の読み方）](reading-lean.md)、[第12話（証明できた範囲）](what-is-proved.md)を読んだ人のための話。
:::

## 1. クーポンを渡してしまった

**ソラ**: 買いものかご(`Basket`)から注文(`Order`)を作るよ。`place` にお客さん(`Customer`)を渡すつもりが、クーポン(`Coupon`)を渡しちゃった。

::: pin
```ruby
class Basket
  def place(customer)
    Order.create!(customer: customer)
  end
end
```
:::

```
ActiveRecord::
  AssociationTypeMismatch:
Customer(#…) expected,
got #<Coupon …>
which is an instance of
Coupon(#…)
```

**ソラ**: 「`Customer` がほしいのに、`Coupon` が来た」。Rails が止めてくれた。(オブジェクトの番号と `Coupon` の中身は省いたよ。)

**ハル**: `Order` には `belongs_to :customer` がある。その `customer` に値を入れるメソッドが、クラスを調べているんだ。

**ソラ**: それなら、`place` の引数の型は、動かさなくてもわかりそう。

**ハル**: では、言いたいことを 1 つの文にしてみよう。

**ハル**: 「`create!` が例外を出さずに戻ってきたなら、渡した値は `Customer` か、`nil` か、`false` だった」。
これを Lean で証明するよ。

**ソラ**: `nil` と `false` も?

::: unpin
:::

## 2. 模型を作る

**ハル**: 本物のコードを見よう。Active Record の中の、大事なところだけ。

::: pin
```ruby
# Rails の中のコード(一部)
def replace(record)
  if record
    raise_on_type_mismatch!(record)
```
```lean
inductive Value where
  | empty   -- nil
  | no      -- false
  | object (ofClass : Bool)
      -- そのクラス?

def replace : Value → Option Value
  | .object false => none
  | value => some value
```
:::

**ソラ**: `if record` だから、`nil` と `false` はクラスを調べない。だから通るんだ。

**ハル**: +👍

**ハル**: 下が、その模型(model)。`inductive` は「この形の、どれか 1 つ」という意味だよ。`Value` には 3 つの形がある。

**ソラ**: 値って、もっといろいろあるよ。文字列とか、数字とか。

**ハル**: 全部 `object` に入る。このメソッドが気にするのは「`Customer` かどうか」だけ。だから、模型にはそれだけを `ofClass` として残した。

**ソラ**: `Option Value` は?

**ハル**: 「値か、なし」。RBS の `Value?` に似ている。ここでは `none` を「例外を出した」の意味に使う。

**ソラ**: 「そのクラスでない `object` なら例外。ほかは、その値が入る」。読めた。

::: unpin
:::

## 3. 場合分けで証明する

**ハル**: 今の 1 文を型で書くと、`(Customer | false)?`。この型に入る値かどうかも、模型に書いておく。

::: pin
```lean
def Value.taken : Value → Bool
  | .empty => true
  | .no => true
  | .object ofClass => ofClass

theorem written_is_taken
    (value : Value)
    (back : (replace value).isSome
      = true) :
    value.taken = true := by
  cases value with
  | empty => rfl
  | no => rfl
  | object ofClass =>
    cases ofClass <;>
      simp_all
        [Value.taken, replace]
```
| 書いてあること | 読み方 |
| --- | --- |
| `(value : Value)` | どんな値でも |
| `(replace value).isSome` | 例外を出さずに戻ってきた |
| `value.taken` | 型に入っている |
:::

**ソラ**: 「どんな値でも、もし例外を出さずに戻ってきたなら、型に入っている」。

**ハル**: 証明の `cases` は「形ごとに分けて考える」。`empty` と `no` は、見たとおり(`rfl`)。

**ハル**: 3 つ目は、`ofClass` が `true` のときと `false` のときに、もう一度分ける。`simp_all` は「定義を開いて、計算して片づけて」。

**ソラ**: もし `Value` に 4 つ目の形があったら?

**ハル**: Lean は「その場合の証明がない」と言って断る。分け忘れはできない。

::: big accent
場合は漏れない
:::

**ソラ**: でも、4 つ目の形を模型に書き忘れたら?

**ハル**: いい質問。それは Lean にはわからない。[第12話（証明できた範囲）](what-is-proved.md)の、写し間違いの話だね。だから、この話の 5 で本物と比べる。

::: unpin
:::

## 4. いくつあっても

**ハル**: `create!` には、名前をいくつも渡せる。`create!(customer: a, note: b)` のように。

**ソラ**: 「1 つでも」「2 つでも」って、終わらないよね。

**ハル**: だから、リストで書く。`assign` は、前から順に入れていく模型。途中で例外が出たら、そこで `false` になる。

::: pin
```lean
theorem assigned_is_taken
    (attributes : List Attribute)
    (value : Value)
    (back :
      assign attributes = true)
    (given : .belongsTo value
      ∈ attributes) :
    value.taken = true := by
  induction attributes with
  | nil => cases given
  | cons first rest ih =>
    simp only [assign,
      Bool.and_eq_true] at back
    cases given with
    | head =>
      exact written_is_taken
        value back.1
    | tail _ later =>
      exact ih back.2 later
```
:::

**ソラ**: 主張だけ読むね。「どんな属性のリストでも、最後まで戻ってきて、その中に `belongs_to` の値があれば、その値は型に入っている」。

**ハル**: 完璧。証明の `induction` は **帰納法(induction)**。ドミノに似ているよ。

1. 空のリストで成り立つ。
2. 短いリストで成り立つなら、1 つ長いリストでも成り立つ。

**ソラ**: この 2 つがあれば、いくつ並んでいても倒れる。

**ハル**: `ih` が「短いほうでは、もう成り立っている」という部品。英語の induction hypothesis(帰納法の仮定)を短くした名前だよ。

::: unpin
:::

## 5. 本物と比べる

**ハル**: ここまでは、模型の話。次に、本物の Active Record に値を渡してみる。

**ハル**: `create!` や `update` など 7 つの呼び方に、8 種類の値を 1 つずつ。メモリの中に作った、実験用のテーブルを使う。

| 渡した値 | 戻ってきた? |
| --- | --- |
| そのクラスのレコード | はい |
| その下のクラスのレコード | はい |
| `nil` | はい |
| 別のクラスのレコード | いいえ |
| `true`、ID、ハッシュ、包んだレコード | いいえ |

**ソラ**: `false` がない。

**ハル**: よく気づいた。`false` は試していない。今の Rails では通るけれど、もっと新しい Rails では別の例外になるから。
定理では、`false` は受け取るほうに入れてある。だから、どちらの Rails でも、定理の言うことは変わらない。

**ハル**: 見た結果は、Lean のファイルになる。これを **証明書(certificate)** と呼んでいる。短くすると、こう。

::: pin
```lean
theorem what_we_saw : agrees [
  (.object true, true),  -- Customer
  (.empty, true),        -- nil
  (.object false, false)] -- Coupon
    = true := by decide +kernel
```
:::

**ソラ**: `agrees` は、「見た結果が、全部 `replace` の答えと同じ」?

**ハル**: そう。もし「別のクラスのレコードでも戻ってきた」と書きかえると、Lean はこう断る。長いので、中を省いて見せるね。

```
error: Tactic `decide` proved that
the proposition
  agrees … = true
is false
```

**ソラ**: 「間違っていることを、証明しました」。はっきり言うなあ。

**ハル**: ただし、証明書が言うのは「試した組み合わせは、模型と同じだった」だけ。試していない値のことは、言っていない。

**ソラ**: そこは、テストと同じなんだね。

::: unpin
:::

## 6. 型になる

**ハル**: 最後に、アプリで使うところ。[第8話（自分のコードの型推論）](your-own-code.md)の `infer_types` をオンにすると、`place` の引数はこうなる。

```rbs
def place:
    (::Customer? customer) -> …
```

**ソラ**: `false` がいなくなったよ。

**ハル**: 定理からは `(Customer | false)?` まで言える。でも、sigfactory の `create!` の RBS は、`false` を受け取らない。`place` は渡すだけだから、それに合わせてあるんだ。

```
app/services/till.rb:4:21: [error]
Cannot pass `Coupon` as `customer`:
`Basket#place` needs a value
of class `Customer`
```

**ソラ**: 動かす前に、`Coupon` が見つかった!

**ハル**: :wow:

**ソラ**: この型が正しいと言えるのは、何のおかげ? まとめてみるね。

| 部分 | 確かめ方 |
| --- | --- |
| 戻れば型どおり | Lean の証明 |
| 模型が Rails と合う | コードを読み、本物を動かして比べた |
| アプリの Rails が同じ中身 | 起動したアプリで、指紋を比べる |
| アプリが `customer=` や `create!` を自分で書いていない | 起動したアプリとコードを見る Ruby。テストで確かめる |
| `place` が必ず `create!` に渡す | sigfactory の Ruby。テストで確かめる |
| `is_a?` でうそをつくオブジェクトはない | 前提(premise)として置いている |

**ハル**: +👏

**ハル**: 証明は、鎖の輪の 1 つ。いちばん強い輪だけど、1 つでは型まで届かない。

**ハル**: 本物は [AssociationWriters.lean](https://github.com/meganemura/sigfactory/blob/main/verification/contracts/gems/activerecord/association_writers/AssociationWriters.lean) にある。この発展編の Lean のコードは、少し小さくしたもの。[ブラウザの中で動かせる](https://live.lean-lang.org/#url=https%3A%2F%2Fraw.githubusercontent.com%2Fmeganemura%2Fsigfactory%2Fmain%2Fdocs%2Flearn%2Fexamples%2Fproofs.lean)。

::: summary ソラのまとめ
- 模型には、そのメソッドが気にすることだけを残す。
- `cases` は場合分け、`induction` は「いくつあっても」を言うためのドミノ。場合の漏れは、Lean が見つける。
- 模型が本物と合うかは、本物を動かして比べる。結果は証明書になって、Lean が模型と照らし合わせる。
:::

**ソラ**: 契約が 1 つなら、わかった。契約がたくさんあって、頼り合っているときは?

**ハル**: [次の話](take-types-back.md) で、[第11話（Leanの定理の読み方）](reading-lean.md)の約束を、最後まで証明しよう。
