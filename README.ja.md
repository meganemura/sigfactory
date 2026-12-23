# sigfactory

**Verified RBS Generation ｜ Ruby と Rails のための RBS 生成と形式検証**

起動した Rails アプリから RBS を生成し、Steep でクエリやメソッド呼び出しの誤りを見つけます。
ライブラリの一部の型契約について、候補を選び、根拠を失った型を撤回し、出力したシグネチャを検査する規則を Lean 4 で証明しています。

[証明の範囲](docs/verified-rbs-generation.md)に、前提と開発時の検査をまとめています。
利用者が Lean をインストールする必要はありません。
実行時の情報収集、RBS のパース、その他の生成経路はこの証明の対象外です。

[![Verified share of all generated shop methods](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-verified.json)](https://meganemura.github.io/sigfactory/#verified)
[![Methods with a type](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-typed-methods.json)](https://meganemura.github.io/sigfactory/)
[![False findings](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-false-lines.json)](https://meganemura.github.io/sigfactory/)
[![Lean theorems](https://img.shields.io/endpoint?url=https://meganemura.github.io/sigfactory/badge-theorems.json)](https://meganemura.github.io/sigfactory/)

検証率のバッジは、サンプルの shop で生成した全メソッドのうち、直接出力まで検証した割合です。
その他のバッジと[ダッシュボード](https://meganemura.github.io/sigfactory/)の数値は、コミットを固定した[対象アプリ](docs/goals.md#target-applications)で定期的に計測した結果です。
その他のバッジは 1 つ目の対象アプリの CodeTriage の値です。
各指標の定義は [docs/metrics.md](docs/metrics.md) にあります。

sigfactory は、起動した Rails アプリからモデルを読み取り、カラムや関連の RBS シグネチャと JSON 形式のメタデータ（facts）を生成します。
生成された RBS を使うことで、標準の Steep でカラム名・関連名の打ち間違いと型の不一致を検出できます。
アプリが ID に[独自の型](docs/rules/README.ja.md#独自の属性型)を使っていれば、別テーブルの ID の誤用も検出できます。
`sigfactory check` は Steep を実行し、これらのエラーをモデルの用語で分かりやすく書き換えて報告します。

また、アプリ内のその他のクラスやモジュールについても、構造を正確に反映し型を `untyped` としたスケルトンを生成します。
そのため、独自の RBS がないアプリでも、初回からクラス未宣言のエラーに埋もれず、実行できない呼び出しを見つけられます。

## ドキュメント

- [会話でわかる sigfactory](https://meganemura.github.io/sigfactory/learn/ja/): RBS と Lean をゼロから説明し、sigfactory の現在地まで話す短い会話
- [RBS を使っている人に向けた sigfactory の紹介](https://meganemura.github.io/sigfactory/learn/ja/for-rbs-users.html): rbs、Steep、rbs_rails、TypeProf などとのつながりと、まだできないこと
- [コマンドリファレンス](docs/commands/README.ja.md): `init`、`rbs`、`check`、`baseline`、`unchecked`、`untyped`、`stats`、`facts` の詳細
- [生成される型定義と Rails の機能別対応](docs/signatures/README.ja.md): スケルトン、Rails の各機能、テスト、ブロックの self 型
- [呼び出しの診断とアプリの RBS の修正](docs/diagnostics/README.ja.md): エラーメッセージの書き換えとアプリ自身の RBS の誤り検出
- [型付けの規則と制約](docs/rules/README.ja.md): 読み書きの型、独自型、`untyped` のまま残るもの

## 動作環境

Ruby 3.4 以上と Steep 2.1 が必要です。
Rails 8.1.4.1 と SQLite で動作を確認しています。

sigfactory はモデルを読むために `bin/rails runner` でアプリを起動します（`init`、`facts`、`rbs` と、facts がないか古いときの `check`）。
テーブルは `db/schema.rb` か `db/structure.sql` から読むので、Rails 8.1 以上で SQLite か PostgreSQL を使うアプリでは、データベースは止まっていてもかまいません。
データベースに聞くのは、ビューや Active Record の知らない型のカラムのように、このファイルだけでは決まらないテーブルだけです。
ほかのアダプターを使うアプリ、カラムの型が変わりうる形でアダプターに手を加えているアプリ、それより古い Rails のアプリでは、接続できるデータベースが必要です。

## クイックスタート

アプリの `Gemfile` に sigfactory を追加します。

```ruby
group :development do
  gem "sigfactory", require: false
end
```

`bundle install` のあと、`sigfactory init` を実行すると、初回の型検査までを 1 コマンドでセットアップできます。

```sh
bundle install
bundle exec sigfactory init
```

sigfactory は RBS コレクションなしでも動作します。
Rails や他の gem のシグネチャは、起動したアプリから構造を読み取って生成し、型が分からない箇所を `untyped` にします。
アプリに `rbs_collection.yaml` がある場合はそのまま活用し、コレクションに含まれない部分だけを sigfactory が補います。

`init` は最後に、コミットするファイルを示します（`Steepfile`、`config/sigfactory.rb`、`.sigfactory/`、`sig/sigfactory/`）。
`.sigfactory/` のうち git に入るのはベースラインだけです。
アプリから読み取った facts（`.sigfactory/facts.json` と `.sigfactory/facts/`）は数十 MB になることがあり、なければ sigfactory が作り直すので、sigfactory が書く `.sigfactory/.gitignore` で git の対象から外しています。
`sig/sigfactory/` のシグネチャは git に入れます。
エディタ、コーディングエージェント、Steep 単体がアプリを起動せずに型を読めて、型の変化も差分で見えるからです。

CI では `RAILS_ENV=development bundle exec sigfactory check --frozen` を実行します。
アプリのテストと同じようにアプリを起動して facts を読み、シグネチャは書き換えません。
環境は `sigfactory rbs` を実行するときと同じにします（指定しなければ `development` です）。
`RAILS_ENV=test` ではルートや gem が変わり、シグネチャも変わるからです。
コミットされたシグネチャが今のアプリから作られるものと違えば、終了コード 2 で終わります。
そのため、新しいシグネチャが要る変更は、誰かが `sigfactory rbs` を実行して書かれたものをコミットするまで CI で失敗します。
CI でアプリを起動したくない場合は、`.sigfactory/.gitignore` から `/facts.json` と `/facts/` を消して、facts もコミットします。
そうすると `check --frozen` は、facts が古いときだけアプリを起動します。
以前から facts をコミットしているアプリはそのまま使えます。
やめる手順は[コマンドの説明](docs/commands/README.ja.md#facts-と-git)にあります。

手動でセットアップする場合は、`sig` を読み込む `Steepfile` を用意して `sigfactory rbs` と `sigfactory check` を実行します。

```ruby
# Steepfile
target :app do
  signature "sig"
  check "app"
end
```

```sh
bundle exec sigfactory rbs
bundle exec sigfactory check
```

クエリでカラム名を打ち間違えるとエラーになり、最も近いカラム名の候補が表示されます。

```ruby
Order.where(customer: @customer, staus: %w[paid shipped])
```

```
$ bundle exec sigfactory check
app/services/checkout.rb:17:37: [error] Order has no column staus. Did you mean status? (columns: id, customer_id, coupon_id, status, total, placed_at, note, created_at, updated_at)
1 diagnostic
```

`sigfactory stats` を実行すると、検査対象ファイルの型カバレッジ、呼び出しカバレッジ、検証カバレッジを確認できます。
CI 向けに `--json` オプションも使えます。

```
$ bundle exec sigfactory stats
Type coverage: 50.00% (5/10 methods)
  scope: 3 checked files (methods with a non-untyped return type count as typed; untyped skeletons and signatures with an untyped return type stay untyped)
Call coverage: 80.00% (80/100 calls)
  breakdown: 80 typed, 15 untyped, 5 error across 3 files
Verified coverage: N/A (no verification evidence at .sigfactory/verified-methods.json)
  scope: all checked files
```

サンプルアプリは `test/fixture/shop` にあります。

### 検査する範囲を選ぶ

Rails アプリでは `check_templates` が既定でオンです。
`check_db` も、sigfactory がマイグレーションに型を付けられるアプリでは既定でオンです。
ほかの 3 つの設定は既定でオフです。
たとえば `config/sigfactory.rb` に `Sigfactory.check_tests = true` と書いて、1 つずつ試せます。
今の検査範囲で型の付く呼び出しを増やすには、まず `infer_types` を試します。
ほかのファイルも検査するには、そのファイルに対応する設定を選びます。

| 設定 | 変わること | 追加の秒数 | エラー | 警告 |
| --- | --- | ---: | ---: | ---: |
| すべてオフ | Steepfile で指定したファイルを検査する | 0 | 1 | 2 |
| `infer_types` | メソッド本体、代入、呼び出しから戻り値、インスタンス変数、引数の型を推論し、生成する RBS に書く | 8.71 | 1 | 2 |
| `check_templates` | ビューとルートを Ruby に変換して検査し、元のファイルの行に問題を表示する | 5.31 | 1 | 3 |
| `check_tests` | テストを実行せずに `test/` と `spec/` の呼び出しを検査する | 4.90 | 1 | 2 |
| `check_db` | `db/` のマイグレーションとスキーマを読み、カラムを定義する呼び出しも検査する | 10.89 | 1 | 2 |
| `check_scripts` | 初期化ファイル、Rake タスク、スクリプトなど、ほかの Ruby ファイルも検査する | 11.46 | 5 | 4 |

例の shop で Ruby 4.0 と scarp 0.2.0 を使い、`sigfactory check --no-baseline --json` を実行しました。
この比較には実際のアプリ名もデータも載せていません。
5 つともオフの検査には 3.15 秒かかりました。
各設定だけをオンにし、毎回新しい shop のコピーで最初の検査を 3 回測った中央値を使いました。
追加の時間には設定変更後に保存済みの facts を更新する時間も含みます。
件数は表示されたエラーと警告の総数です。
shop のルートで `resources` が見つからないというエラーのように、型の不足で表示されるものもあります。

sigfactory はアプリのビューとルートも Ruby に変換して読み、元のファイルの行に問題を表示します。
検査から外すには `Sigfactory.check_templates = false` と書きます。

`infer_types` をオンにしても、public メソッドの引数には型がつきません。
どのコードからも呼べるので、何のクラスが渡されるか決まらないからです。
そのかわりに、メソッドが引数に何を必要とするかを書く、実験中の機能があります。
コマンドごとに環境変数 `SIGFACTORY_INTERFACES=1` を指定すると、本体が必ず `name` を呼ぶ引数に、`name` を持つ RBS の interface がつきます。

```rbs
def greeting: (::Sigfactory::_Needs_name person) ?{ (?) -> untyped } -> ::String
```

すると `check` は、`name` のない `Order` を渡すような、必ず失敗するとわかる呼び出しをエラーにします。
別の引数が真のときだけ `name` を呼ぶ場合は、その引数の値ごとにオーバーロードを書きます。
`nil` かもしれないレコードや、ただの数値を渡す呼び出しのように、必ず失敗するとは言い切れないものがあると、引数は `untyped` のままで、どの呼び出しもエラーになりません。
interface は、値が何のクラスかを述べません。
そのため `sigfactory stats` は、その値への呼び出しを型のついた呼び出しに入れず、`interface only` の行に分けて数えます。
詳しくは [本体が必要とするメソッドの interface を引数につける](docs/signatures/README.ja.md#本体が必要とするメソッドの-interface-を引数につける) を見てください。

Steepfile を変えずにアプリのテストも検査するには、`config/sigfactory.rb` に `Sigfactory.check_tests = true` を書きます。
すると型検査器は、`app/` を検査するターゲットで `test/` と `spec/` も読みます。
これは Steepfile のテキストを読み替えるだけで、ファイルそのものは変えません。
`app/` を検査するターゲットがない、2 つ以上ある、または Steepfile のテキストにそのターゲットのブロックが名前つきで見えないときは、どのターゲットもテストを読まず、`sigfactory untyped` が理由を表示します。
sigfactory がまだ型をつけないヘルパーをテストが呼ぶので、既定ではオフです。
テストのヘルパーが require する gem は、前からあるクラスにメソッドを混ぜ込むことがあります。
たとえば Mocha は、すべてのオブジェクトに `stubs` と `expects` を混ぜ込みます。
これはテストのプロセスでだけ正しいので、sigfactory はそれを `sig/sigfactory/_tests/` に書きます。
そのときテストは専用のターゲットで検査されます。
これは `app/` を検査するターゲットの写しで、そのフォルダも読みます。
`app/` を検査するターゲットは、そのフォルダを読みません。
`sigfactory init` が書く Steepfile はそのフォルダを除くので、ふつうに `steep check` で `app/` を検査するときも読みません。

sigfactory は、同じターゲットで `db/` のマイグレーションとスキーマのファイルも読みます。
古いマイグレーションがもうないコードを呼んでいる場合など、検査から外すには `Sigfactory.check_db = false` と書きます。
後のマイグレーションで消える列を使うマイグレーションは、実行される時点では正しいので、その使い方は指摘しません。
マイグレーションはスキーマの命令を `method_missing` 経由で呼び、それは接続に送られます。
どのデータベース設定も 1 つのアダプターを指し、マイグレーションの実行戦略が Active Record のものなら、sigfactory はアダプターのメソッドをマイグレーションに宣言します。
さらに `create_table` と `change_table` のブロックにアダプターが作るものの型を付け、`ActiveRecord::Schema[8.1].define` のブロックの self にも型を付けます。
そのため `t.strng` や `add_colum` は検査の行になります。
それ以外では命令を宣言しないので、オンにするとその 1 つずつが検査の行になります。
そのため、アダプターが複数あるアプリ、RBS コレクションが `ActiveRecord::Migration` を宣言しているアプリ、Rails アプリでないプロジェクトでは、`check_db` は既定でオフです。

`Sigfactory.check_tasks = true` で、アプリを検査するターゲットに `lib/tasks/**/*.rake` だけを追加できます。既定ではオフです。

`Sigfactory.check_scripts = true` は、同じターゲットでアプリのほかの Ruby ファイルも読ませます。

`Sigfactory.grape_type_inputs = true` は、[Grape](https://github.com/ruby-grape/grape) の API のルートで読む `params[:key]` に、その上の `params do` ブロックから型をつけます。
`requires :id, type: Integer` があれば `params[:id]` は `Integer` になり、リクエストが空にできる場合は nil も含みます。
Grape の検査のあとでコードが書き換えるかもしれないキーは型なしのままで、理由は `sigfactory untyped` が示します。
既定ではオフです。

`Sigfactory.grape_check_entities = true` は、`present order, with: OrderEntity` に渡すオブジェクトを entity と照合します。
entity が expose する名前はオブジェクトのメソッドでなければならず、`documentation: { type: Integer }` に書いた型はそのメソッドが返す型と合っていなければなりません。
たとえば、`OrderEntity` は `nmae` を expose しているが `Order` にそのメソッドはない、と指摘します。
既定ではオフです。

`Sigfactory.active_model_type_attributes = true` は、フォームオブジェクトのようにテーブルを持たないクラスの属性に、`ActiveModel::Attributes` の宣言から型をつけます。
`attribute :quantity, :integer` があれば `quantity` は `Integer` か nil になり、変換できない値を渡す `form.quantity = Date.today` は検査の行になります。
型がつくのは整数、浮動小数点数、10 進数、真偽値、文字列です。
日付と時刻は、知らない値を変換せずにそのまま返すので、型なしのままです。
起動のあとに動くコードが属性を宣言し直したり、変換を通さずに値を書いたりするかもしれないときも型なしのままで、その行は `sigfactory untyped` が示します。
この型には前提が 1 つあり、`sigfactory assumed` が表示します。フォームに渡る値は Ruby 自身のクラスと同じように変換できる、という前提です。
既定ではオフです。

`Sigfactory.graphql_type_arguments = true` は、[GraphQL](https://graphql-ruby.org/) の mutation や resolver が受け取る値に、宣言した引数から型をつけます。
`argument :count, Integer` があれば `resolve` の `count:` は `Integer` になり、input object の値を読むメソッドにも同じように型がつきます。
型がつくのは整数、浮動小数点数、文字列、真偽値、日付、時刻、enum、input object です。
enum の型は、`("paid" | "pending")` のように値そのものを並べたものになります。
リストは、クエリが中に nil を入れられるので、型なしのままです。
`ID` も、文字列でありながら整数のキーに渡して使うものなので、型なしのままです。
必須の引数に型がつくのは、schema で `allow_legacy_invalid_variable_usages(false)` を指定しているときだけです。
指定がないと、graphql-ruby は必須の引数に nil が届くクエリの一部を、ログに警告を出すだけで受け付けます。
この型は、graphql-ruby 2.6.16 と 2.6.17 のコードを読んで確かめたものです。
ほかの版を使うアプリでは、その版のコードを読んで確かめるまで型はつきません。
`prepare` や `loads` のある引数と、ほかのコードが値を渡すかもしれない引数も型なしのままで、理由は `sigfactory untyped` が示します。
既定ではオフです。

`Sigfactory.check_config = true` は、通常の検査に `config/` 以下の Ruby ファイルを加えます。
`routes.rb` と `sigfactory.rb` は除きます。両方を有効にしても各ファイルを読むのは一度です。
`check_config` を有効にして、起動したアプリが確認済みのメソッドを継承しているときは、
`Rails.application.configure` のブロックの self をアプリとして読みます。
初期化ファイル全体の self は変えません。既定では無効です。

importmap-rails、Puma、SitemapGenerator は、`config/importmap.rb`、`config/puma.rb`、`config/sitemap.rb` をそれぞれ自分のオブジェクトの上で動かします。
sigfactory は、ファイルの中身を 1 行も動かさずに、それがどのオブジェクトかを各ライブラリに聞きます。
そのため `pin`、`threads`、`add` はそのオブジェクトの呼び出しになり、綴りの間違いは検査の行になります。
ライブラリの答えが 1 つのクラスに決まらないときは、ファイルの先頭の階層を `Object` として読み、理由は `sigfactory untyped` が示します。

Rake ファイルは Rake が動かすとおり、Rake の DSL を持つ Ruby の main オブジェクトの上で読むので、`task` や `namespace` はそこで self の呼び出しになります。
`config/`、`lib/`、Rake タスク、`Rakefile`、`config.ru`、そして `bin/` と `script/` にある Ruby のシバンで始まるスクリプトです。
これらのファイルは sigfactory がまだ型をつけないメソッドで Rails や Rake を呼ぶので、既定ではオフです。

ヘルパーが `rspec/rails` を読み込み、確認済みの設定が使われているとき、グループの `type:` に直接書いたシンボルに応じて request、controller、helper、routing、feature のモジュールを取り込みます。
ヘルパーで `config.infer_spec_type_from_file_location!` を直接呼ぶと、型の指定がないときだけフォルダ名から補います。
グループが取り込むのは、そのファイル自身が読み込むファイルのモジュールだけです。
先頭の `require`、`Dir[Rails.root.join("spec/support/**/*.rb")].each { |file| require file }` のようにパターンを直接書いた読み込み、`.rspec` の `--require` をたどります。
式で指定した型は推測しません。
モジュールを選べない理由は `sigfactory untyped` で確認できます。

### Rails アプリのない gem

`*.gemspec` がちょうど 1 つあり `bin/rails` がないフォルダでは、`init`、`rbs`、`check`、`untyped` がプロジェクトをテキストから読み、そのコードを一切実行しません。
Steepfile は Steep と同じように読みます。
sigfactory は検査するファイルが定義するクラスとモジュールごとに `untyped` の骨組みを書きます。
骨組みにはメソッドと定数が入り、メンバーをシンボルで書いた `Struct.new` や `Data.define` のクラスには読み出しのメソッドと `new` も入ります。
sigfactory 独自の型はまだ付きません。
`define_method`、ブロックの中の `def`、`method_missing` など、テキストから決まらないものは `sigfactory untyped` が一覧にします。
`config/sigfactory.rb` は書かれたとおりにスイッチだけを読み、どのスイッチも `true` か `false` を取ります。

## コマンド

どのコマンドもアプリのルートディレクトリで実行します。
オプションや終了コードの詳細は [コマンドリファレンス](docs/commands/README.ja.md) を参照してください。

| コマンド | 説明 |
| --- | --- |
| `sigfactory init` | `Steepfile`、`config/sigfactory.rb`、facts、RBS、`.sigfactory/baseline.json` をまとめて準備する |
| `sigfactory rbs` | facts とアプリ自身の RBS から `sig/sigfactory/` を生成する（入力が変わったときだけアプリを起動）。自分で書いた RBS はこのフォルダーの外に置く。中にあると、sigfactory は消さずに停止する |
| `sigfactory check [PATH ...]` | facts と RBS を更新し、Steep で型検査する（`--json`、`--frozen`、`--no-baseline`） |
| `sigfactory baseline` | 既存の診断と `untyped` 呼び出しを `.sigfactory/baseline.json` に記録する |
| `sigfactory unchecked [PATH ...]` | レシーバが `untyped` のため検査できないクエリ呼び出しと候補モデルを一覧表示する |
| `sigfactory untyped` | `untyped` のまま残した箇所、理由、対処方法を一覧表示する。シグネチャのない gem のクラスは gem ごとの数で出し、`--all` で 1 つずつ出す |
| `sigfactory untyped --roots` | レシーバーの型が最初に分からなくなった原因ごとに呼び出しを一度ずつ数え、多い順に表示します。コードの 1 行がアプリのインスタンス変数すべての型を止めているときは、その変数への呼び出しをその行に数えます。型を一つ書けば直る件数の予測ではありません。`--json` で 1 行に 1 件を出します。 |
| `sigfactory untyped --lines [--passed REPORT]` | RBS を 1 行書くと呼び出しの型が決まるメソッドを表示します。「はい」と答えるだけで済むものが先で、次がいくつかの型から選ぶものです。それぞれの中では、決まる呼び出しの多い順です。型の分からないレシーバーをたどってそのメソッドの引数に行き着く呼び出しの数、呼び出し側が渡している型を入れた書き始めの 1 行、private にするだけで足りるかどうかを出します。コードが引数に対して呼ぶメソッドをすべて持つクラスが 3 つ以下なら、そのクラスではないかと問いかけます。`sigtap run --untyped --dir DIR -- COMMAND` でテストを動かし、`sigtap report DIR --json` の出力を `--passed` に渡すと、テストが渡したクラス、呼び出しの数、最初のテストの行を質問に添えます。どれも推測で、型としては書きません。テストが見せるのは、メソッドが受け取る値の一部です。件数は 1 行で決まる上限です。`--json` で 1 行に 1 件を出します。 |
| `sigfactory assumed [PATH ...]` | `check` が前提を置いて通した箇所（モデルのメソッドは保存済みのレコードで実行される、など）と、出荷する型それぞれの前提を一覧表示する。アプリで成り立たない前提があれば、その文を `config/sigfactory.rb` に `Sigfactory.does_not_hold "..."` と書き写すと、それに立つ型は untyped のままになる |
| `sigfactory templates DIR` | アプリのテンプレートを、各行をテンプレートの同じ行に置いた Ruby として書き出す。型検査器が注釈をつけて読む Ruby ファイルも書き出し、型検査器が見つけた呼び出しを添える。リネームの道具が読む形（`templates.json`、コンパイルしたファイル、`noted/`、`calls.json`） |
| `DIR` 内のルート | Rails 8 以降では `templates.json` の `routes` に変換先を記録し、ルートの定義行にアクションの呼び出しを置きます。`unsettled_routes` に変換できない宛先と理由を、各ビューの `default_render` に既定で表示するアクションを記録します。`check_templates` でルートも検査します。 |
| `sigfactory checked [--frozen] DIR` | 同じものを書く。`--frozen` なら `check --frozen` と同じく、コミット済みのシグネチャが今のアプリと合うかを確かめる。ただしテンプレートは `check_templates` が on のときだけ。`check` がファイルの代わりに読むもの。Steepfile は検査に使うものに、アプリのすべての Ruby ファイル（テスト、`db/`、`config/`、Rake タスク、スクリプト）の検査を足したもので、リネームの道具がすべての呼び出しを見られる |

| `sigfactory facts [--json]` | アプリを起動してモデル情報を読み取り、`.sigfactory/facts.json` と `.sigfactory/facts/` に書き出す |

## scarp による型検査

[scarp](https://rubygems.org/gems/scarp) は Rust で書かれた型検査器で、Steep 2.1 と同じ診断を出力します。
`scarp` gem が bundle に含まれ、対応プラットフォーム（Apple Silicon の macOS または glibc の Linux）のバイナリがある場合、`sigfactory check`、`baseline`、`unchecked`、`init` は自動的に scarp を使います。
サンプルアプリの検査時間は、Steep で 8.3 秒、scarp で 1.2 秒でした。

```ruby
group :development do
  gem "sigfactory", require: false
  gem "scarp", require: false
end
```

それ以外のプラットフォームや gem がない環境では Steep を使います。
`SIGFACTORY_CHECKER=steep` で Steep を強制でき、`SIGFACTORY_CHECKER=scarp` を指定すると scarp が使えない場合にエラーで停止します。
両者の結果が異なる場合は Steep が正となります。

`scarp` gem は特定の `rbs` バージョン（現在は 4.2.0）に固定されているため、Gemfile に追加すると `Gemfile.lock` の `rbs` バージョンが変わることがあります。
`rbs` が変わると、次のコマンド実行時に `.sigfactory/facts.json` が自動で更新されます（手動で更新する場合は `sigfactory facts` を実行してください）。
固定先の `rbs` に型定義が含まれない標準ライブラリが `Steepfile` に書かれている場合、sigfactory はその名前を読み飛ばし、その旨を表示します。
Steep を直接実行するとそこで止まるため、直接使う場合は `library` 行からその名前だけを外し、ほかの名前は残してください。
sigfactory は bundle 内の `require "scarp"` からのみ scarp を探すため、bundle 外にインストールした `scarp` バイナリは使いません。
別の `rbs` バージョン（4.3.0 など）を維持する必要があるアプリでは、`scarp` gem を入れずに Steep で検査してください。

## しくみ

`sigfactory facts` は、アプリ自身の bundle を使い、`bin/rails runner` 経由でアプリ内で `lib/sigfactory/reflect.rb` を実行します。
それ以外の処理は書き出された JSON を読むだけで、アプリを起動しません。

- `lib/sigfactory/declarations.rb`: アプリ自身の RBS ファイルとライブラリの型定義を読み込みます。
- `lib/sigfactory/outline.rb`: テストなど、オートローダーが読み込まない検査対象コードを Prism でソースから解析します。
- `lib/sigfactory/signatures.rb`: facts、型宣言、アウトラインから RBS を生成します。
- `lib/sigfactory/false_signatures.rb`: アプリ自身の RBS の宣言内容と、起動したアプリの実態を照合します。
- `lib/sigfactory/undefined_claims.rb`: gem の RBS が宣言しているのに、gem のどこにも定義がないメソッドを見つけます。
- `lib/sigfactory/project.rb` と `lib/sigfactory/scarp_project.rb`: Steep および scarp との橋渡しを担います。
- `lib/sigfactory/results.rb`: `config/sigfactory.rb` でオンにしたとき、アプリ自身のメソッドの本体に型検査器がつけた型を、そのメソッドの結果の型にします(既定ではオフです。[メソッドの本体から結果の型を書く](docs/signatures/README.ja.md#メソッドの本体から結果の型を書く)を見てください)。

## 協力のお願い

sigfactory はまだ限られた公開アプリでしか検証できていません。
次の 3 つの協力が開発を前に進める力になります（どれもコーディングエージェントに任せられます）。

- **自分のアプリで試す**
  [自分のアプリで試す](docs/try-on-your-app.md) に、エージェント向けのプロンプトを用意しています。
  使い捨てのブランチで sigfactory を動かし、アプリ固有の名前を取り除いたうえで、送信前に issue の全文を確認できます。
- **Rails の機能に Lean の契約を追加する**
  [`verification/metrics/features/`](verification/metrics/features) のうち、モデルがない機能や対象アプリで未検証の機能がオープンな課題です。
  進め方は [CONTRIBUTING.md](CONTRIBUTING.md) を参照してください。
- **エージェントにキューの作業を任せる**
  [CONTRIBUTING.md](CONTRIBUTING.md#3-let-your-agent-work-a-queue) に、キューから issue を 1 つ取り、リポジトリのスキルで作業し、プルリクエストを開いて次の issue に進むプロンプトを用意しています。
  キューには、書くべき契約、足すべき型付け規則、検証すべきマージ済みの変更があります。

## ライセンス

MIT ライセンスです。
詳細は [LICENSE](LICENSE) を参照してください。
