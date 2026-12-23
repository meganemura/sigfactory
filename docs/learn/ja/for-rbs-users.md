---
title: "RBS を使っている人に向けた sigfactory の紹介"
description: "rbs、Steep、rbs_rails、TypeProf などを知っている人へ。考え方と、今できること、まだできないこと。"
---

2026 年 12 月 23 日

sigfactory は、Rails アプリを一度起動して、そのアプリの RBS を書く道具です。
その RBS を使って、Steep がアプリのコードを検査します。
rbs と Steep、そして RBS のコミュニティが作ってきたものの上で動いています。

この文章では、sigfactory がどんな考えで作られていて、今どこまでできるかを紹介します。
ほかの道具と優劣をつけるための文章ではありません。
目的が違えば、合う作り方も違います。

sigfactory は、まだ開発の途中です。
できないことも、「[まだできないこと](#s-まだできないこと)」の節に書きました。

## 今できること

- **アプリ全体の RBS を書きます。** モデルのカラム、関連、enum、ルートのヘルパー、それに、アプリが定義しているクラスとメソッドの一覧です。
  型がわからないところは `untyped` にします。
- **RBS がまだない Rails アプリでも、Steep の検査を始められます。** `sigfactory init` が、Steepfile を作って、最初の検査まで進めます。
- **Steep が見つけた間違いを、読みやすくします。** カラムや関連の綴りの間違いと、カラムに合わない値の指摘を、モデルの言葉で言い直します。
  ほかの指摘の文は、Steep が書いたままです。
  ビューも検査します。テストは、設定すれば検査します。
- **手で書いた RBS が、動いているアプリと食い違っていたら知らせます。**
- **足りない型を案内します。** `sigfactory untyped` は、型がつかない場所と、その理由を見せます。
  `--lines` をつけると、RBS を 1 行書けば効きそうなメソッドを、答えやすいものから順に並べます。
- **アプリのコードから、メソッドの結果などの型を見つけます。** 初期設定ではオフです。

## RBS の道具とのつながり

sigfactory が書くのは、普通の RBS です。
ほかの道具とは、次のようにつながっています。

| 道具 | してくれること | sigfactory とのつながり |
| --- | --- | --- |
| [rbs](https://github.com/ruby/rbs) | 型を書く言語。Ruby 本体と標準ライブラリの型 | 土台です。Ruby 本体の型は、rbs に入っているものをそのまま使います |
| [Steep](https://github.com/soutaro/steep) | 宣言された型と、コードの照合 | 検査を任せています。アプリのコードの型を見つけるときも、Steep に聞きます |
| [gem_rbs_collection](https://github.com/ruby/gem_rbs_collection) | コミュニティが手入れする、gem の RBS | アプリに入っていれば、その宣言を使います |
| [rbs_rails](https://github.com/pocke/rbs_rails) | 起動した Rails アプリから、モデルとパスヘルパーの RBS を作る | 2020 年から続く、先輩にあたる道具です。アプリを起動して読むところが同じです |
| [TypeProf](https://github.com/ruby/typeprof) | 型を書いていないコードの型を推論し、エディタで見せる | コードから型を推論するところが重なります |
| [rbs-inline](https://github.com/soutaro/rbs-inline) と、rbs 本体のインライン宣言 | 人が考えた型を、コードのすぐ隣に書ける。rbs-inline の機能は、rbs 本体に入っていく予定です | 人が型を書く場所です。sigfactory には、この役目はありません |
| [rbs-trace](https://github.com/sinsoku/rbs-trace) | コードを動かして、実際に渡った値の型を集める | 型の手がかりが違います。sigfactory は、カラムやメソッドの定義を読みます |

`sig/` に人が書いた RBS は、sigfactory も読みます。
そこで宣言したものは、書き直しません。
rbs_rails が書いた RBS も同じです。
サンプルの Shop アプリに、rbs_rails の RBS と、gem_rbs_collection の RBS を一緒に置いても、指摘の数は変わりませんでした。

## 考え方 1: アプリごとの RBS を書く

みんなで使う gem の RBS には、1 つ 1 つのアプリのカラムまでは書けません。
rbs_rails は、カラムや関連のメソッドを、アプリごとの RBS にしてくれます。
sigfactory も同じ考えです。
sigfactory の RBS では、`where` などの引数にも、モデルのカラムを書き並べます。

```ruby
Order.where(staus: "paid")
# Order has no column staus. Did you mean status?
```

(指摘は、短くしてあります。)

その代わり、RBS は大きくなります。
サンプルの Shop アプリでは、`Order` のファイルだけで約 460 KB です。
人が読んだり、手を入れたりするのには向きません。
rbs_rails は、Active Record が作るメソッドに[範囲をしぼって](https://github.com/pocke/rbs_rails/blob/master/DESIGN.md)いて、同じ `Order` のファイルが約 17 KB です。
読める大きさの RBS がほしいときは、rbs_rails のほうが合います。

## 考え方 2: 型を下から積む

sigfactory は、確かなものから順番に型を決めます。
どの段も、すでに決まった型だけを使います。

1. **アプリの事実。** 起動したアプリから、カラム、関連、enum、ルート、クラスとメソッドの一覧を読みます。
2. **契約(contract)。** Rails や gem のメソッドの一部について、何を返すかを、条件つきで持っています。
   次の節で説明します。
3. **アプリのコード。** わかった型を RBS に書いて、型チェッカーに聞き直します。
   新しくわかった型を書き足し、増えなくなるまで繰り返します。
   この段は、初期設定ではオフです。
4. **人。** 外から来る JSON の中身のように、コードのどこにも書いていないものは、人に書いてもらいます。

3 段目は、たとえばこう進みます。

```ruby
class GiftNote
  # String
  def title = "Gift note"
  # title が String なので、Integer
  def width = title.length
  # width が Integer なので、bool
  def wide? = width > 20
  # untyped
  def config = JSON.parse(File.read("gift.json"))
end
```

このように推論が進むところは、TypeProf と同じです。
上の 4 つは、TypeProf でも同じ型になりました。

引数では、選んだ方法が違います。
`greeting(person)` に `Customer` を渡す呼び出しがあれば、TypeProf は `person` が `Customer` だと教えてくれます。
コードを理解するのに、とても役に立つ情報です。
sigfactory は、書いた型をもとに、合わない呼び出しを断ります。
まだ見えていない呼び出しを断ってしまわないように、公開メソッドの引数は `untyped` のままにします。
用心する分だけ、教えられることは少なくなります。

## 考え方 3: わからないところは untyped のまま残す

確かめられなかった型は書かずに、`untyped` のままにします。
理由は `sigfactory untyped` で見られます。
そのため、型がつかない場所はまだたくさんあります。

gem のメソッドには、契約という方法を試しています。
型と一緒に、その型を確かめたときのメソッドの中身を記録しておく方法です。

| 契約に入っているもの | 例 |
| --- | --- |
| 前提 | `ActiveRecord::Core#present?` の中身は、`true` を返すだけ |
| 型 | `def present?: () -> true` |

アプリに入っているメソッドの中身が記録と同じなら、型を書きます。
違えば、`untyped` に戻します。

契約を 1 つ作るには、gem のコードを読み、動かして確かめます。
手間がかかるので、今あるのは、Rails などの公開 API のごく一部です。
gem_rbs_collection には、多くの人が書き、レビューしてきた RBS が、ずっと広い範囲でそろっています。
契約は、その代わりになるものではありません。

## Lean で証明しているのは規則の一部

sigfactory の紹介文には「Verified RBS Generation」(検証された RBS 生成)とあります。
全部を証明した、という意味ではありません。
証明があるのは、おもに契約の型を扱う規則です。

たとえば、ある型の前提が崩れたら、その型を頼りにしていた型も取り消します。
頼り方は、輪になることもあります。
例を試すだけでは不安が残ったので、残しすぎも消しすぎもないことを、Lean 4 で証明しました。

| 確かめたいこと | どうやって |
| --- | --- |
| 契約の型は、Lean で書いた模型(model)の上で正しいか | 証明 |
| 型を取り消すとき、残しすぎも消しすぎもないか | 証明 |
| 契約の型がそのまま RBS に出たかを調べる検査は、違いを見落とさないか | 証明 |
| 模型は、本物の Rails と合うか | 本物を動かして比べる |
| アプリの事実を、正しく読めたか | テスト |
| アプリのコードから見つけた型は、正しいか | おもにテスト。証明は始めたばかり |
| RBS のパーサと型チェッカー | 信じて使う |

証明しているのは規則です。
その規則どおりに Ruby のプログラムが動いているかは、テストで見ています。
Lean が動くのは sigfactory を開発するときだけで、使う人のアプリの RBS を Lean が調べるわけではありません。
くわしい境目は[文書](https://github.com/meganemura/sigfactory/blob/main/docs/verified-rbs-generation.md)にあります。

## まだできないこと

- **間違った指摘が残っています。** 計測している 3 つの公開アプリのどれでも、間違った指摘のほうが、正しい指摘より多いです。
  これは、コードの型を見つける機能をオンにして、ビュー、テスト、マイグレーションも検査した計測です。数字は[第13話](how-far.md)にあります。
- **アプリのコードから型を見つける機能は、初期設定ではオフです。** 正しいコードを間違いだと言うことが、まだあるからです。
- **公開メソッドの引数は、ほとんど `untyped` です。**
- **Rails 以外では、つく型がまだ少ないです。** gem やふつうの Ruby のプロジェクトでも動きますが、できることは限られます。
- **RBS を作るときに、Rails アプリの起動が必要です。** 起動しなくても使える道具のほうが、手軽です。
- **対応している Steep は 2.2 系だけです。** ほかの系列の Steep には対応していません。
  Ruby は 3.4 以上が必要です。
- **1.0 の前です。** 設定や出力の形は、変わることがあります。
  この文章は、GitHub にある開発中の版で確かめました。リリース済みの 0.3.0 には、ビューの検査や `untyped --lines` など、まだ入っていないものがあります。

## 目指しているところ

ここに書くのは目標で、今できていることではありません。

目標は、全部の場所に型をつけることではなく、**わかっていることを、わかっているだけ狭く書く**ことです。
Ruby のコードは、値のクラスより先に、値に何ができればいいかを知っていることがよくあります。
RBS には、それを書くための `interface` があります。
そこで、型を 3 段で考えています。

| 段 | 書くもの | 言えること |
| --- | --- | --- |
| 1 | クラス、クラスの union、リテラル | どんな値が来るか |
| 2 | `interface` | 来た値が、何に答える必要があるか |
| 3 | `untyped` と、その理由 | まだ何もわからない |

たとえば、どう呼んでも `person.name` を実行するメソッドなら、2 段目までは書けます。

```rbs
interface _Needs_name
  def name: (?) -> untyped
end

class ThankYouNote
  def greeting: (_Needs_name person) -> String
end
```

`true` か `false` の引数で必要なメソッドが変わるときは、オーバーロードに分けて書きます。
これはまだ[実験](what-it-needs.md)で、初期設定ではオフです。
4 つの公開アプリで試すと、引数 1,429 個のうち 402 個に `interface` がつきました。
クラスがついた引数は 0 個で、残りは `untyped` です。

人に書いてもらう型は、そのアプリを知っている人なら迷わず書けるものだけにしたいと考えています。
外から来る値のクラスが、その例です。

型が足りているかは、改名で確かめています。
型だけを頼りに、アプリが自由に変えられる名前の 90% を、安全に改名できることが目標です。
今は、3 つの公開アプリで 61% から 71% です。
これも、コードの型を見つける機能をオンにして、ビュー、テスト、マイグレーションも検査した計測です。
改名できる名前の中には、人が見て確かめることが残るものもあります。
もう 1 つの目標は、間違った指摘を 0 にすることです。

## 目的に合わせて選ぶ

一緒に使えるものも多いので、目的から選ぶための目安です。

| したいこと | 合う道具 |
| --- | --- |
| 書きながら、エディタで型を見たい | TypeProf |
| モデルとパスヘルパーの RBS を、読める大きさでほしい | rbs_rails と gem_rbs_collection |
| 自分の考えた型を、コードと一緒に残したい | 手で書く RBS、またはインライン宣言 |
| gem の RBS を使いたい、みんなで育てたい | gem_rbs_collection |
| 動いているコードから、型の宣言を作りたい | rbs-trace |
| 型を書いていない Rails アプリで、アプリ全体の RBS を用意して、間違いを探してみたい | sigfactory と Steep |

sigfactory を試すとき、`sig/` にある RBS はそのまま残ります。
sigfactory が RBS を書く場所は、`sig/sigfactory/` の中だけです。

## 確かめた版と資料

2026 年 12 月 23 日に、次の版で確かめました。
ほかの道具の説明に間違いや足りないところがあれば、[issue](https://github.com/meganemura/sigfactory/issues) で教えてください。

| 道具 | 版 | 見たもの |
| --- | --- | --- |
| rbs | 4.4.0 | [README](https://github.com/ruby/rbs)、[インライン宣言の文書](https://github.com/ruby/rbs/blob/master/docs/inline.md) |
| Steep | 2.1.0 で実行。2.2.0 の資料も読んだ | [README](https://github.com/soutaro/steep)、[CHANGELOG](https://github.com/soutaro/steep/blob/master/CHANGELOG.md) |
| gem_rbs_collection | リビジョン 0a68f5d5 で実行 | [README](https://github.com/ruby/gem_rbs_collection)、[CONTRIBUTING](https://github.com/ruby/gem_rbs_collection/blob/main/docs/CONTRIBUTING.md) |
| rbs_rails | 0.13.1 で実行 | [README](https://github.com/pocke/rbs_rails)、[DESIGN](https://github.com/pocke/rbs_rails/blob/master/DESIGN.md)、ソース |
| TypeProf | 0.33.2 で実行 | [README](https://github.com/ruby/typeprof) |
| rbs-inline | 0.14.0 | [README](https://github.com/soutaro/rbs-inline) |
| rbs-trace | 0.7.0 | [README](https://github.com/sinsoku/rbs-trace) |

sigfactory の数字は、同じ日の計測です。
`Order` のファイルの大きさは[コミット 5267e3a](https://github.com/meganemura/sigfactory/blob/5267e3a5f7f96bc716a69c25c6d7a6a9099c58cc/test/fixture/shop/sig/sigfactory/order.rbs) のものです。
改名と指摘は[コミット 91cb041](https://github.com/meganemura/sigfactory/commit/91cb041e9d0f3c01c6931b9a0ddc07824db2be7d)、`interface` は[コミット 74c7dff](https://github.com/meganemura/sigfactory/commit/74c7dff2590c0eef37e51995ef9bc477c3650f73) のものです。
`interface` の内訳は、CodeTriage が 196 個中 43 個、Writebook が 265 個中 59 個、Lobsters が 484 個中 173 個、Campfire が 484 個中 127 個です。
