---
title: "RBS を使っている人に向けた sigfactory の紹介"
description: "rbs、Steep、rbs_rails、TypeProf などを知っている人へ。考え方と、今できること、まだできないこと。"
---

2026 年 12 月 24 日

sigfactory は、Rails アプリを一度起動して、そのアプリ用の RBS を生成するツールです。
その RBS を使って、Steep がアプリのコードを検査します。
rbs と Steep、そして RBS コミュニティが築いてきたエコシステムの上で動いています。

この文章では、sigfactory がどんな考えで作られていて、今どこまでできるかを紹介します。
ほかのツールと優劣をつけるための文章ではありません。
目的が違えば、合う作り方も違います。

sigfactory は、まだ開発の途中です。
できないことも、「[まだできないこと](#s-まだできないこと)」の節にまとめました。

## 今できること

- **アプリ全体の RBS を生成します。** モデルのカラム、関連、enum、ルートヘルパー、それにアプリが定義しているクラスとメソッドの一覧です。
  型がわからないところは `untyped` にします。
- **RBS がまだない Rails アプリでも、Steep の検査を始められます。** `sigfactory init` が `Steepfile` を作り、最初の検査まで進めます。
- **Steep が見つけた間違いを読みやすくします。** カラムや関連の綴りの間違いと、カラムに合わない値の指摘を、モデルの言葉で言い直します。
  ほかの指摘の文は Steep の出力のままです。
  ビューも検査します。テストは設定すれば検査できます。
- **手で書いた RBS が、起動したアプリの実態と食い違っていれば知らせます。**
- **足りない型を案内します。** `sigfactory untyped` は、型が付かない場所とその理由を表示します。
  `--lines` を付けると、RBS を 1 行書けば効きそうなメソッドを、判断しやすいものから順に並べます。
- **アプリのコードから、メソッドの戻り値などの型を推論します。** 初期設定ではオフです。

## RBS のツールとのつながり

sigfactory が生成するのは、標準的な RBS です。
ほかのツールとは、次のようにつながっています。

| ツール | してくれること | sigfactory とのつながり |
| --- | --- | --- |
| [rbs](https://github.com/ruby/rbs) | 型を書く言語。Ruby 本体と標準ライブラリの型 | 土台です。Ruby 本体の型は、rbs に入っているものをそのまま使います |
| [Steep](https://github.com/soutaro/steep) | 宣言された型とコードの照合 | 検査を任せています。アプリのコードの型を推論するときも Steep を使います |
| [gem_rbs_collection](https://github.com/ruby/gem_rbs_collection) | コミュニティが手入れする gem の RBS | アプリに入っていれば、その宣言を優先して使います |
| [rbs_rails](https://github.com/pocke/rbs_rails) | 起動した Rails アプリから、モデルとパスヘルパーの RBS を生成する | 2020 年から続く先行ツールです。アプリを起動して読み取る点が共通しています |
| [TypeProf](https://github.com/ruby/typeprof) | 型を書いていないコードの型を推論し、エディタで見せる | コードから型を推論する部分が重なります |
| [rbs-inline](https://github.com/soutaro/rbs-inline) と rbs 本体のインライン宣言 | 人が考えた型をコードのすぐ隣に書ける。rbs-inline の機能は rbs 本体へ取り込まれていく予定 | 人が型を書くためのツールです。sigfactory にはこの役割はありません |
| [rbs-trace](https://github.com/sinsoku/rbs-trace) | コードを実行して、実際に渡された値の型を集める | 型の手がかりが異なります。sigfactory はカラムやメソッドの定義を読み取ります |

`sig/` に人が書いた RBS は sigfactory も読み込み、そこで宣言されたものは上書きしません。
rbs_rails が生成した RBS も同じです。
サンプルの Shop アプリに、rbs_rails の RBS と gem_rbs_collection の RBS を一緒に置いても、指摘の数は変わりませんでした。

## 考え方 1: アプリごとの RBS を生成する

みんなで使う gem の RBS には、1 つ 1 つのアプリのカラムまでは書けません。
rbs_rails は、カラムや関連のメソッドをアプリごとの RBS にしてくれます。
sigfactory も同じ考えです。
sigfactory の RBS では、`where` などの引数にもモデルのカラムを書き並べます。

```ruby
Order.where(staus: "paid")
# Order has no column staus. Did you mean status?
```

(指摘は短くしてあります。)

その代わり、RBS は大きくなります。
サンプルの Shop アプリでは、`Order` のファイルだけで約 460 KB です。
人が読んだり手を入れたりするのには向きません。
rbs_rails は Active Record が作るメソッドに[範囲をしぼって](https://github.com/pocke/rbs_rails/blob/master/DESIGN.md)おり、同じ `Order` のファイルが約 17 KB です。
人が読める大きさの RBS がほしいときは、rbs_rails のほうが合います。

## 考え方 2: 型を下から積み上げる

sigfactory は、確かなものから順番に型を決めます。
どの段も、すでに決まった型だけを使います。

1. **アプリの事実。** 起動したアプリから、カラム、関連、enum、ルート、クラスとメソッドの一覧を読み取ります。
2. **契約(contract)。** Rails や gem のメソッドの一部について、何を返すかを条件付きで持っています。
   次の節で説明します。
3. **アプリのコード。** わかった型を RBS に書き出し、型チェッカーに聞き直します。
   新しくわかった型を書き足し、増えなくなるまで繰り返します。
   この段は初期設定ではオフです。
4. **人。** 外から来る JSON の中身のように、コードのどこにも書いていないものは人に書いてもらいます。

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

このように推論が進むところは TypeProf と同じです。
上の 4 つは、TypeProf でも同じ型になりました。

`greeting(person)` に `Customer` を渡す呼び出しがあれば、TypeProf は `person` が `Customer` だと教えてくれます。
コードを理解するのに、とても役に立つ情報です。
sigfactory も、アプリのメソッドの引数の型は呼び出しから決めます。
ただし、生成した型をもとに合わない呼び出しをエラーとして断るので、呼び出しをすべて見つけられたときにだけ型を書きます。
gem が同じ名前のメソッドを呼ぶかもしれないときや、型のわからない値を渡す呼び出しがあるときは、クラスを書きません。
gem のコードを調べるときは、使う人の呼び出しが見えないので、公開メソッドの引数を `untyped` のままにします。
慎重にする分、推論できる範囲は狭くなります。

## 考え方 3: わからないところは untyped のまま残す

確かめられなかった型は書かずに、`untyped` のままにします。
理由は `sigfactory untyped` で確認できます。
そのため、型が付かない場所はまだたくさんあります。

gem のメソッドには、契約という方法を試しています。
型と一緒に、その型を確かめたときのメソッドの中身を記録しておく方法です。

| 契約に入っているもの | 例 |
| --- | --- |
| 前提 | `ActiveRecord::Core#present?` の中身は、`true` を返すだけ |
| 型 | `def present?: () -> true` |

アプリに入っているメソッドの中身が記録と同じなら、型を出力します。
違えば、`untyped` に戻します。

契約を 1 つ作るには、gem のコードを読み、実際に動かして確かめます。
手間がかかるため、今あるのは Rails などの公開 API のごく一部です。
gem_rbs_collection には、多くの人が書き、レビューしてきた RBS がずっと広い範囲でそろっています。
契約は、その代わりになるものではありません。

## Lean で証明しているのは規則の一部

sigfactory の紹介文には「Verified RBS Generation」(検証された RBS 生成)とあります。
全部を証明した、という意味ではありません。
証明があるのは、おもに契約の型を扱う規則です。

たとえば、ある型の前提が崩れたら、その型に依存していた型も取り消します。
依存関係は循環することもあります。
例を試すだけでは不安が残ったため、残しすぎも消しすぎもないことを Lean 4 で証明しました。

| 確かめたいこと | どうやって |
| --- | --- |
| 契約の型は、Lean で書いた模型(model)の上で正しいか | 証明 |
| 型を取り消すとき、残しすぎも消しすぎもないか | 証明 |
| 契約の型がそのまま RBS に出たかを調べる検査は、違いを見落とさないか | 証明 |
| 模型は、本物の Rails と合うか | 本物を動かして比べる |
| アプリの事実を、正しく読めたか | テスト |
| アプリのコードから推論した型は、正しいか | おもにテスト。証明は始めたばかり |
| RBS のパーサと型チェッカー | 信じて使う |

証明しているのは規則です。
その規則どおりに Ruby のプログラムが動いているかは、テストで確認しています。
Lean が動くのは sigfactory を開発するときだけで、利用者のアプリの RBS を Lean が検査するわけではありません。
くわしい境目は[文書](https://github.com/meganemura/sigfactory/blob/main/docs/verified-rbs-generation.md)にあります。

## まだできないこと

- **間違った指摘が残っています。** 計測している 3 つの公開アプリのうち 1 つでは、間違った指摘のほうが正しい指摘より多いです。
  これは、コードの型を推論する機能をオンにして、ビュー、テスト、マイグレーションも検査した計測です。数字は[第13話](how-far.md)にあります。
- **アプリのコードから型を推論する機能は、初期設定ではオフです。** 正しいコードを間違いと指摘してしまうケースがまだあるためです。
- **引数には、型が付かないことがまだ多いです。** 呼び出しをすべて見つけられず、本体を見ても必要なメソッドがわからない引数は、`untyped` のままです。
- **Rails 以外では、付く型がまだ少ないです。** gem や通常の Ruby プロジェクトでも動きますが、できることは限られます。
- **RBS を生成するときに、Rails アプリの起動が必要です。** 起動せずに使えるツールのほうが手軽です。
- **対応している Steep は 2.2 系だけです。** ほかの系列の Steep には対応していません。
  Ruby は 3.4 以上が必要です。
- **1.0 の前です。** 設定や出力の形は変わることがあります。
  この文章は GitHub にある開発中の版で確認しました。リリース済みの 0.3.0 には、ビューの検査や `untyped --lines` など、まだ入っていないものがあります。

## 目指しているところ

ここに書くのは目標であり、今できていることではありません。

目標は、すべての場所に型を付け、その型が何を信じているかを短い一覧で示すことです。
そのうち sigfactory が受け持つのは、**コードからわかることを、わかっている範囲でできるだけ狭く書く**ことです。
残りはコーディングエージェントが約束として書き、2 つは必ず分けて示します。
Ruby のコードは、値のクラスより先に、値に何ができればいいかを知っていることがよくあります。
RBS には、それを表すための `interface` があります。
そこで、型を 3 段で考えています。

| 段 | 書くもの | 言えること |
| --- | --- | --- |
| 1 | クラス、クラスの union、リテラル | どんな値が来るか |
| 2 | `interface` | 渡された値がどのメソッドを持つ必要があるか |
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
これも、コードから型を推論する機能の一部です([第9話](what-it-needs.md))。初期設定ではオフです。
4 つの公開アプリで試すと、引数 1,430 個のうち 451 個に `interface` が付きました。
クラスなどの型が付いた引数は 356 個で、残りは `untyped` です。
この 356 個には、どんな値でもよいとわかった引数(`top`)も入っています。

人に書いてもらう型は、そのアプリを知っている人なら迷わず書けるものだけにしたいと考えています。
外から来る値のクラスが、その例です。

型が足りているかは、リネームで確かめています。
型だけを頼りに、アプリが自由に変えられる名前の 90% を安全にリネームできることが目標です。
今は 3 つの公開アプリで 62% から 75% です。
これも、コードの型を推論する機能をオンにして、ビュー、テスト、マイグレーションも検査した計測です。
リネームできる名前の中には、人が見て確かめることが残るものもあります。
もう 1 つの目標は、間違った指摘を 0 にすることです。

## 目的に合わせて選ぶ

一緒に使えるものも多いので、目的から選ぶための目安です。

| したいこと | 合うツール |
| --- | --- |
| 書きながら、エディタで型を見たい | TypeProf |
| モデルとパスヘルパーの RBS を、読める大きさでほしい | rbs_rails と gem_rbs_collection |
| 自分の考えた型を、コードと一緒に残したい | 手で書く RBS、またはインライン宣言 |
| gem の RBS を使いたい、みんなで育てたい | gem_rbs_collection |
| 動いているコードから、型の宣言を作りたい | rbs-trace |
| 型を書いていない Rails アプリで、アプリ全体の RBS を用意して、間違いを探してみたい | sigfactory と Steep |

sigfactory を試すとき、`sig/` にある RBS はそのまま残ります。
sigfactory が RBS を出力する場所は、`sig/sigfactory/` の中だけです。

## 確認したバージョンと資料

ほかのツールは、2026 年 12 月 23 日に次のバージョンで確認しました。
ほかのツールの説明に間違いや足りないところがあれば、[issue](https://github.com/meganemura/sigfactory/issues) で教えてください。

| ツール | バージョン | 見たもの |
| --- | --- | --- |
| rbs | 4.4.0 | [README](https://github.com/ruby/rbs)、[インライン宣言の文書](https://github.com/ruby/rbs/blob/master/docs/inline.md) |
| Steep | 2.1.0 で実行。2.2.0 の資料も読んだ | [README](https://github.com/soutaro/steep)、[CHANGELOG](https://github.com/soutaro/steep/blob/master/CHANGELOG.md) |
| gem_rbs_collection | リビジョン 0a68f5d5 で実行 | [README](https://github.com/ruby/gem_rbs_collection)、[CONTRIBUTING](https://github.com/ruby/gem_rbs_collection/blob/main/docs/CONTRIBUTING.md) |
| rbs_rails | 0.13.1 で実行 | [README](https://github.com/pocke/rbs_rails)、[DESIGN](https://github.com/pocke/rbs_rails/blob/master/DESIGN.md)、ソース |
| TypeProf | 0.33.2 で実行 | [README](https://github.com/ruby/typeprof) |
| rbs-inline | 0.14.0 | [README](https://github.com/soutaro/rbs-inline) |
| rbs-trace | 0.7.0 | [README](https://github.com/sinsoku/rbs-trace) |

sigfactory の数字は、次のコミットでの計測です。
`Order` のファイルの大きさは[コミット 5267e3a](https://github.com/meganemura/sigfactory/blob/5267e3a5f7f96bc716a69c25c6d7a6a9099c58cc/test/fixture/shop/sig/sigfactory/order.rbs) のものです。
リネームと指摘は[コミット 3a77dd4](https://github.com/meganemura/sigfactory/commit/3a77dd4da542f0a16a6f36ee28d4aa3affde90a3)、`interface` は[コミット 73dae12](https://github.com/meganemura/sigfactory/commit/73dae1239ea3cb97e81527778fc0368e475605c7) のものです。
`interface` の内訳は、CodeTriage が 191 個中 48 個、Writebook が 271 個中 77 個、Lobsters が 482 個中 195 個、Campfire が 486 個中 131 個です。
