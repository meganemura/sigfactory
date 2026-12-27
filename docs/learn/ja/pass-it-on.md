---
title: "sigfactory 実例 4: 渡すだけの引数"
---

::: summary この話の内容
受け取った引数を、そのまま別のメソッドに渡すだけのメソッドがある。そのときは「渡す先と同じ型」と書いていい。広すぎも狭すぎもしないことを、Lean で言う。
:::

## 1. そのまま渡す

**ソラ**: お客さんを登録するクラスを書いたよ。受け取った名前をそのまま渡す方法と、文字列に直してから渡す方法を試してみた。

::: pin
```ruby
class SignUp
  def start(name)
    Customer.create!(name: name)
  end

  def polite(name)
    Customer.create!(name: name.to_s)
  end
end
```
:::

**ハル**: `Customer.create!` の RBS では、`name` は `String`。`7` を渡すと、`sigfactory check` が見つける。

**ソラ**: じゃあ、`SignUp.new.start(7)` と書いたら?

**ハル**: `start` は、`name` に何をしている?

**ソラ**: 渡しているだけ。じゃあ、`start` の `name` も `String` でいいんじゃない?

**ハル**: `polite` は?

**ソラ**: `to_s` してから渡すから、`7` でも大丈夫。こっちを `String` にしたら、言いすぎになる。

**ハル**: では、いつなら言っていいのか。それを定理にしよう。

::: unpin
:::

## 2. メソッドの中身を模型にする

**ハル**: メソッドの中身のうち、引数に関係のあるところだけを写す。

::: pin
```lean
inductive Body (V : Type) where
  | done                -- 終わり
  | stop                -- raise
  | hand (next : Body V)
      -- name をそのまま渡す
  | change (make : V → V)
      (next : Body V)
      -- name.to_s のように変えて渡す
  | choose (way : V → Bool)
      (yes no : Body V)
      -- if で分かれる
```
:::

**ソラ**: `start` は `hand` して `done`。`polite` は `change` して `done`。

**ハル**: +👍

**ハル**: `(next : Body V)` は「続きも、同じ形のどれか」。だから、長いメソッドでも書ける。ただし、くり返しや `rescue` は、この形にはない。`V` は値の種類で、何でもいい。

**ハル**: 次に、「言っていい形か」を調べる関数。

```lean
def always : Body V → Bool
  | .done => false
  | .stop => true
  | .hand next => only next
  | .change _ _ => false
  | .choose _ yes no =>
      always yes && always no
```

**ソラ**: 渡さずに `done` なら `false`。変えて渡しても `false`。`if` なら、両方とも `true` でないとだめ。

**ハル**: `only` は、「そのあとは、同じ値のほかは渡さない」。
`raise` で終わる道が `true` なのは、そこを通ると、どのみち戻ってこないから。

::: unpin
:::

## 3. ぴったり同じ

**ハル**: 定理はこう。`T` は、渡す先が受け取る値の決まりだよ。

::: pin
```lean
theorem same_as_the_callee
    (T : V → Prop) (body : Body V)
    (h : always body = true) (v : V)
    (ended : ends body v = true) :
    (∀ w ∈ handed body v, T w) ↔ T v
```
| 書いてあること | 読み方 |
| --- | --- |
| `always body = true` | どの道でも、そのまま渡す形なら |
| `ends body v = true` | `raise` で終わらない `v` なら |
| `∀ w ∈ handed body v, T w` | 渡した値が全部、渡す先の決まりに合う |
| `↔ T v` | もとの `v` が決まりに合うのと、同じこと |
:::

**ソラ**: `↔` は、[答え合わせ](check-the-answer.md) で見た。「どちらかが成り立てば、もう一方も」。

**ハル**: 両方向あるのが大事なんだ。右から左は?

**ソラ**: 「`v` が `String` なら、渡した値も全部 `String`」。`start` に正しい値を渡せば、中の `create!` でも型に合う。

**ハル**: 左から右は?

**ソラ**: 「渡した値が `String` なら、`v` も `String` だった」。つまり、`String` でない `v` を渡すと、かならず `create!` のところで決まりを破る。

**ハル**: だから、`start(7)` を断るのは、`create!(name: 7)` を断るのと同じこと。言いすぎでも、見のがしでもない。

::: unpin
:::

## 4. 証明できない形

**ソラ**: `always` の条件を、もう少しゆるくできない? 「どれかの道で渡せばいい」とか。

**ハル**: できない。できないことも、Lean で示せる。例を 1 つ出せばいいんだ。**反例(counterexample)** という。

::: pin
```lean
-- 渡す先は true だけを受け取る。
-- 呼ぶ人は false を渡す。
example :
    let T := fun v : Bool =>
      v = true
    let body : Body Bool :=
      .change (fun _ => true) .done
    (∀ w ∈ handed body false, T w) ∧
      ¬ T false := by
  simp [handed]
```
:::

**ソラ**: 途中で `true` に変えて渡すから、渡した値は決まりに合っている。でも、もとの `false` は合っていない。

**ソラ**: `¬` は「…ではない」だね。左だけ成り立って、右は成り立たない。

**ハル**: だから、`change` があるときに `T` と書くと、動いていた呼び出しを断ってしまう。`polite(7)` が、それだね。

**ハル**: 本物のファイルには、「`if` の片方だけで渡す」の反例もある。

**ソラ**: 証明は「ここまでは言える」、反例は「ここから先は言えない」。

**ハル**: +🎉

::: unpin
:::

## 5. 本物で見る

**ハル**: どちらのメソッドもまだ呼ばずに、Shop アプリで動かしてみよう。[第8話（自分のコードの型推論）](your-own-code.md)の `infer_types` をオンにする。初期設定ではオフだよ。

```
$ bundle exec sigfactory rbs
```

```rbs
def start: (::String name) -> …
def polite: (_Needs_to_s name) -> …
```

**ソラ**: `start` は `String`。`polite` は「`to_s` を持っているもの」。

**ハル**: 上の型は一部を省いたよ。`SignUp` はファイル名のコメントを省いて `app/services/sign_up.rb` に保存してね。次に `start(7)` と `polite(7)` を呼んで、`check` してみよう。指摘を一つ抜き出して、途中で改行したよ。

```ruby
# app/services/desk.rb
class Desk
  def run
    SignUp.new.polite(7)
    SignUp.new.start(7)
  end
end
```

```
app/services/sign_up.rb:3:27: [error]
Customer.name takes String, not Integer.
```

**ソラ**: `start` の中だ。`create!` を呼ぶ行だね!

**ハル**: うん。今度は呼び出しから、どちらの引数も `Integer` と分かった。`polite` は `create!` に渡す前に `to_s` で文字列にしているね。

**ハル**: 最初の `start` の型は、「呼ぶ人は `String` を渡して」というお願い。「中の `name` はかならず `String`」という保証ではない。型のわからない値は、今までどおり渡せるから。

**ハル**: だから sigfactory は、引数をほかのことにも使っているメソッドには、この型を書かない。

## 6. 証明のないところ

**ソラ**: [第9話（引数に必要な型）](what-it-needs.md)の「かならず `name` を呼ぶ」の `interface` も、同じように証明してあるの?

**ハル**: いいや。考え方は似ているけれど、そちらの決まりには、まだ Lean の証明がない。テストで確かめている。

::: pin
| 決まり | 今の証拠 |
| --- | --- |
| 渡すだけの引数は、渡す先と同じ型 | 模型の上で、Lean の証明 |
| [第9話（引数に必要な型）](what-it-needs.md)の `belongs_to` に渡す引数の型は `Customer` か `nil` | 渡す先の契約(contract)に、Lean の証明 |
| かならず呼ぶメソッドを `interface` にする | テスト |
| Ruby のコードから、上の形を読み取るところ | テスト |
:::

**ソラ**: 最後の行は、どの決まりにもいるね。

**ハル**: そう。`start` が「`hand` して `done`」だと読むのは、Ruby のプログラム。読み間違えたら、定理は正しくても、型は間違う。

::: unpin
:::

::: summary ソラのまとめ
- 引数をそのまま渡すだけなら、渡す先と同じ型と書いていい。`↔` は、広すぎも狭すぎもしないという意味。
- 値を変えてから渡す場合まで含めると何が困るかを、反例で示した。
- 型は、呼ぶ人へのお願い。値の保証ではない。
- `infer_types` をオンにするとつく型で、初期設定ではオフ。[第9話（引数に必要な型）](what-it-needs.md)の `interface` の決まりには、まだ証明がない。
:::

**ソラ**: 形を読み取るところも、Lean に近づけられないの?

**ハル**: それをやっているのが、[次の話](your-code-in-lean.md) だよ。
